[Diagnostics.CodeAnalysis.SuppressMessageAttribute("PSReviewUnusedParameter", "", Justification = "Read by Add-Cluster through script scope.")]
param(
    [string[]]$Clusters = @("c1", "c2"),
    [int]$Count = 0,
    [string]$Archive = "",
    [int]$BaseApiPort = 6441,
    [int]$BaseHttpPort = 8081,
    [int]$BaseHttpsPort = 8441,
    [ValidateSet("none", "first", "all")][string]$InitZarf = "none"
)
. (Join-Path $PSScriptRoot "common.ps1")

$topology = New-Object System.Collections.Generic.List[object]

function Add-Cluster([string]$Name) {
    $i = $topology.Count + 1
    if ($i -gt 15) { throw "At most 15 clusters are supported." }
    $c = [PSCustomObject]@{
        Name       = $Name
        ConfigFile = Join-Path $GenDir "kind-$Name.yaml"
        ApiPort    = $BaseApiPort + $i - 1
        HttpPort   = $BaseHttpPort + $i - 1
        HttpsPort  = $BaseHttpsPort + $i - 1
        NodePort   = 30000 + $i * 100
        PodSubnet  = "10.$(240 + $i).0.0/16"
        SvcSubnet  = "10.$(90 + $i).0.0/16"
        NodeIP     = ""
    }
    $topology.Add($c)
    $c
}

function Write-Utf8([string]$Path, [string]$Text) {
    [System.IO.File]::WriteAllText($Path, $Text.Replace("`r`n", "`n"), (New-Object System.Text.UTF8Encoding $false))
}

& (Join-Path $PSScriptRoot "01-load-images.ps1")
New-Item -ItemType Directory -Force -Path $GenDir | Out-Null

if ($Archive) {
    $archivePath = (Resolve-Path $Archive).Path
    $archiveName = [System.IO.Path]::GetFileNameWithoutExtension($archivePath) -replace '\.tar$', ''
    $extractDir = Join-Path $RootDir "configs\imported\$archiveName"
    if (Test-Path $extractDir) { Remove-Item -Recurse -Force $extractDir }
    New-Item -ItemType Directory -Force -Path $extractDir | Out-Null
    & "$env:SystemRoot\System32\tar.exe" -xf $archivePath -C $extractDir
    Assert-ExitCode "Extracting $archivePath"

    $files = @(Get-ChildItem -Path $extractDir -Recurse -File | Where-Object { $_.Extension -in ".yaml", ".yml" } | Sort-Object FullName)
    if ($files.Count -eq 0) { throw "No .yaml or .yml files found in $archivePath" }

    foreach ($file in $files) {
        $content = [System.IO.File]::ReadAllText($file.FullName)
        $name = if ($content -match '(?m)^name:\s*([^\s#]+)') { $Matches[1] } else { $file.BaseName }
        $c = Add-Cluster $name
        $header = ""
        if ($content -notmatch '(?m)^name:') { $header += "name: $name`n" }
        if ($content -notmatch '(?m)^networking:') {
            $header += "networking:`n  podSubnet: `"$($c.PodSubnet)`"`n  serviceSubnet: `"$($c.SvcSubnet)`"`n  apiServerPort: $($c.ApiPort)`n"
        }
        if ($content -notmatch 'image:') {
            $content = $content -replace '(?m)^([ \t]*)-([ \t]*)role:(.*?)\r?$', "`$0`n`$1 `$2image: $NodeImage"
        }
        Write-Utf8 $c.ConfigFile ($header + $content)
    }
} else {
    $names = if ($Count -gt 0) { 1..$Count | ForEach-Object { "cluster-$_" } } else { Split-Name $Clusters }
    foreach ($name in $names) {
        $c = Add-Cluster $name
        Write-Utf8 $c.ConfigFile @"
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
name: $name
networking:
  podSubnet: "$($c.PodSubnet)"
  serviceSubnet: "$($c.SvcSubnet)"
  apiServerPort: $($c.ApiPort)
nodes:
- role: control-plane
  image: $NodeImage
  extraPortMappings:
  - containerPort: 80
    hostPort: $($c.HttpPort)
    protocol: TCP
  - containerPort: 443
    hostPort: $($c.HttpsPort)
    protocol: TCP
  - containerPort: $($c.NodePort)
    hostPort: $($c.NodePort)
    protocol: TCP

"@
    }
}

$cli = Get-ContainerCli
foreach ($c in $topology) {
    if ((Get-KindCluster) -contains $c.Name) {
        Write-Host "Cluster '$($c.Name)' already exists."
    } else {
        & kind create cluster --config $c.ConfigFile --wait 90s
        Assert-ExitCode "kind create cluster $($c.Name)"
    }
    $c.NodeIP = (& $cli inspect "$($c.Name)-control-plane" --format "{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}").Trim()
    Assert-ExitCode "$cli inspect"
}

Write-Host "Adding cross-cluster routes..."
foreach ($src in $topology) {
    foreach ($dst in $topology) {
        if ($src.Name -eq $dst.Name) { continue }
        foreach ($net in $dst.PodSubnet, $dst.SvcSubnet) {
            & $cli exec "$($src.Name)-control-plane" ip route replace $net via $dst.NodeIP dev eth0
            Assert-ExitCode "Adding route $net on $($src.Name)"
        }
    }
}

Write-Host "Configuring *.mesh DNS in CoreDNS..."
$hosts = ($topology | ForEach-Object { "            $($_.NodeIP) $($_.Name)-control-plane $($_.Name).mesh`n" }) -join ""
$meshBlock = "        hosts { # mesh`n$hosts            fallthrough`n        }`n"
foreach ($c in $topology) {
    $ctx = "kind-$($c.Name)"
    $corefile = (& kubectl --context $ctx -n kube-system get configmap coredns -o jsonpath='{.data.Corefile}') -join "`n"
    Assert-ExitCode "Reading CoreDNS config for $($c.Name)"
    $corefile = $corefile -replace '(?ms)^ *hosts \{ # mesh\n.*?^ *\}\n', ''
    $corefile = $corefile -replace '(?m)^(?= *kubernetes cluster\.local)', $meshBlock.Replace('$', '$$')
    $corefilePath = Join-Path $GenDir "Corefile-$($c.Name)"
    Write-Utf8 $corefilePath $corefile
    $manifest = & kubectl --context $ctx -n kube-system create configmap coredns "--from-file=Corefile=$corefilePath" --dry-run=client -o yaml
    Assert-ExitCode "Rendering CoreDNS config for $($c.Name)"
    $manifest | & kubectl --context $ctx apply -f - | Out-Null
    Assert-ExitCode "Applying CoreDNS config for $($c.Name)"
    & kubectl --context $ctx -n kube-system rollout restart deployment/coredns | Out-Null
    Assert-ExitCode "Restarting CoreDNS on $($c.Name)"
    Remove-Item -Force $corefilePath
}

if ($InitZarf -ne "none") {
    $targets = if ($InitZarf -eq "first") { @($topology[0]) } else { $topology }
    foreach ($c in $targets) {
        & kubectl config use-context "kind-$($c.Name)" | Out-Null
        Assert-ExitCode "kubectl config use-context"
        & (Join-Path $PSScriptRoot "03-init-zarf.ps1")
    }
}

$table = $topology | Format-Table -AutoSize @(
    @{ Label = "CLUSTER"; Expression = { $_.Name } },
    @{ Label = "CONTEXT"; Expression = { "kind-$($_.Name)" } },
    @{ Label = "NODE-IP"; Expression = { $_.NodeIP } },
    @{ Label = "API"; Expression = { $_.ApiPort } },
    @{ Label = "HTTP"; Expression = { $_.HttpPort } },
    @{ Label = "HTTPS"; Expression = { $_.HttpsPort } },
    @{ Label = "NODEPORT"; Expression = { $_.NodePort } },
    @{ Label = "POD-SUBNET"; Expression = { $_.PodSubnet } }
) | Out-String
$summary = $table.TrimEnd() + "`n`nClusters resolve each other as <cluster>.mesh. Pod and service subnets are routed between nodes.`n"
Write-Host $summary
Write-Utf8 (Join-Path $GenDir "topology.txt") $summary
