[CmdletBinding()]
param(
    [string[]]$Clusters = @("c1", "c2"),
    [int]$Count = 0,
    [string]$Archive = "",
    [int]$BaseApiPort = 6441,
    [int]$BaseHttpPort = 8081,
    [int]$BaseHttpsPort = 8441,
    [ValidateSet("none", "first", "all")]
    [string]$InitZarf = "none"
)

$ErrorActionPreference = "Continue"
if (Test-Path Variable:PSNativeCommandUseErrorActionPreference) {
    $PSNativeCommandUseErrorActionPreference = $false
}
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RootDir = Split-Path -Parent $ScriptDir
$BinDir = Join-Path $RootDir "bin"
$env:PATH = "$BinDir;$env:PATH"

# Load offline node image
& (Join-Path $ScriptDir "01-load-images.ps1")

$GenDir = Join-Path $RootDir "configs\generated"
if (-not (Test-Path $GenDir)) {
    New-Item -ItemType Directory -Force -Path $GenDir | Out-Null
}

$parsedConfigs = @()

if (-not [string]::IsNullOrEmpty($Archive)) {
    $archivePath = Resolve-Path $Archive -ErrorAction Stop
    Write-Host "`n=== Unpacking Kind Configs Archive: $archivePath ===" -ForegroundColor Cyan
    $archiveName = [System.IO.Path]::GetFileNameWithoutExtension($archivePath)
    $extractDir = Join-Path $RootDir "configs\imported\$archiveName"
    if (Test-Path $extractDir) { Remove-Item -Recurse -Force $extractDir }
    New-Item -ItemType Directory -Force -Path $extractDir | Out-Null

    # Extract using tar.exe (supports .zip, .tar, .tar.gz, .tgz on Windows)
    & tar.exe -xf $archivePath -C $extractDir
    if ($LASTEXITCODE -ne 0) {
        # Fallback to Expand-Archive if tar fails on zip
        if ($archivePath -match "\.zip$") {
            Expand-Archive -Path $archivePath -DestinationPath $extractDir -Force
        } else {
            throw "Failed to extract archive: $archivePath"
        }
    }

    $yamlFiles = Get-ChildItem -Path $extractDir -Recurse -File | Where-Object { $_.Extension -in @(".yaml", ".yml") } | Sort-Object FullName
    if ($yamlFiles.Count -eq 0) {
        throw "No .yaml or .yml Kind configuration files found in archive: $archivePath"
    }

    Write-Host "Discovered $($yamlFiles.Count) Kind configuration(s) in archive." -ForegroundColor Green

    for ($i = 0; $i -lt $yamlFiles.Count; $i++) {
        $idx = $i + 1
        $file = $yamlFiles[$i]
        $content = Get-Content -Raw $file.FullName
        
        # Extract cluster name from YAML or fallback to filename
        $cName = if ($content -match "(?m)^\s*name:\s*([^\s#]+)") { $matches[1] } else { [System.IO.Path]::GetFileNameWithoutExtension($file.Name) }

        $apiPort = $BaseApiPort + $i
        $httpPort = $BaseHttpPort + $i
        $httpsPort = $BaseHttpsPort + $i
        $nodePortBase = 30000 + ($idx * 100)
        $podSubnet = "10.24$idx.0.0/16"
        $svcSubnet = "10.9$idx.0.0/16"

        # Sanitize and ensure airgap image + non-conflicting networking
        $lines = $content -split "`r?`n"
        $newLines = @()
        $hasNetworking = ($content -match "(?m)^\s*networking:")
        $hasName = ($content -match "(?m)^\s*name:")

        if (-not $hasName) {
            $newLines += "name: $cName"
        }
        if (-not $hasNetworking) {
            $newLines += "networking:"
            $newLines += "  podSubnet: `"$podSubnet`""
            $newLines += "  serviceSubnet: `"$svcSubnet`""
            $newLines += "  apiServerPort: $apiPort"
        }

        foreach ($line in $lines) {
            $newLines += $line
            # Ensure airgap node image on roles if missing
            if ($line -match "^\s*-\s*role:\s*(control-plane|worker)") {
                $newLines += "  image: kindest/node:v1.37.0"
            }
        }

        $patchedContent = $newLines -join "`n"
        $targetFile = Join-Path $GenDir "kind-$cName.yaml"
        $patchedContent | Set-Content -Path $targetFile

        $parsedConfigs += [PSCustomObject]@{
            Index = $idx
            Name = $cName
            ConfigFile = $targetFile
            ApiPort = $apiPort
            HttpPort = $httpPort
            HttpsPort = $httpsPort
            NodePort = $nodePortBase
            PodSubnet = $podSubnet
            SvcSubnet = $svcSubnet
        }
    }
} elseif ($Count -gt 0) {
    for ($i = 0; $i -lt $Count; $i++) {
        $idx = $i + 1
        $cName = "cluster-$idx"
        $apiPort = $BaseApiPort + $i
        $httpPort = $BaseHttpPort + $i
        $httpsPort = $BaseHttpsPort + $i
        $nodePortBase = 30000 + ($idx * 100)
        $podSubnet = "10.24$idx.0.0/16"
        $svcSubnet = "10.9$idx.0.0/16"

        $configYaml = @"
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
name: $cName
networking:
  podSubnet: "$podSubnet"
  serviceSubnet: "$svcSubnet"
  apiServerPort: $apiPort
nodes:
- role: control-plane
  image: kindest/node:v1.37.0
  extraPortMappings:
  - containerPort: 80
    hostPort: $httpPort
    protocol: TCP
  - containerPort: 443
    hostPort: $httpsPort
    protocol: TCP
  - containerPort: $nodePortBase
    hostPort: $nodePortBase
    protocol: TCP
"@
        $configFile = Join-Path $GenDir "kind-$cName.yaml"
        $configYaml | Set-Content -Path $configFile

        $parsedConfigs += [PSCustomObject]@{
            Index = $idx
            Name = $cName
            ConfigFile = $configFile
            ApiPort = $apiPort
            HttpPort = $httpPort
            HttpsPort = $httpsPort
            NodePort = $nodePortBase
            PodSubnet = $podSubnet
            SvcSubnet = $svcSubnet
        }
    }
} else {
    for ($i = 0; $i -lt $Clusters.Count; $i++) {
        $idx = $i + 1
        $cName = $Clusters[$i]
        $apiPort = $BaseApiPort + $i
        $httpPort = $BaseHttpPort + $i
        $httpsPort = $BaseHttpsPort + $i
        $nodePortBase = 30000 + ($idx * 100)
        $podSubnet = "10.24$idx.0.0/16"
        $svcSubnet = "10.9$idx.0.0/16"

        $configYaml = @"
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
name: $cName
networking:
  podSubnet: "$podSubnet"
  serviceSubnet: "$svcSubnet"
  apiServerPort: $apiPort
nodes:
- role: control-plane
  image: kindest/node:v1.37.0
  extraPortMappings:
  - containerPort: 80
    hostPort: $httpPort
    protocol: TCP
  - containerPort: 443
    hostPort: $httpsPort
    protocol: TCP
  - containerPort: $nodePortBase
    hostPort: $nodePortBase
    protocol: TCP
"@
        $configFile = Join-Path $GenDir "kind-$cName.yaml"
        $configYaml | Set-Content -Path $configFile

        $parsedConfigs += [PSCustomObject]@{
            Index = $idx
            Name = $cName
            ConfigFile = $configFile
            ApiPort = $apiPort
            HttpPort = $httpPort
            HttpsPort = $httpsPort
            NodePort = $nodePortBase
            PodSubnet = $podSubnet
            SvcSubnet = $svcSubnet
        }
    }
}

Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host "    Airgap Multi-Cluster Provisioner & Interconnect       " -ForegroundColor Cyan
Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host "Target Clusters : $(($parsedConfigs.Name) -join ', ')"
Write-Host "Base API Port   : $BaseApiPort"
Write-Host "Base HTTP Port  : $BaseHttpPort"
Write-Host "Base HTTPS Port : $BaseHttpsPort"
Write-Host "Zarf Init Mode  : $InitZarf"
Write-Host "==========================================================" -ForegroundColor Cyan

$topology = @()

foreach ($cfg in $parsedConfigs) {
    $cName = $cfg.Name
    $configFile = $cfg.ConfigFile

    Write-Host "`n--- Provisioning Cluster: $cName ---" -ForegroundColor Cyan
    $existing = try { (& (Join-Path $BinDir "kind.exe") get clusters 2>$null) } catch { @() }
    if ($existing -and ($existing -contains $cName)) {
        Write-Host "Cluster '$cName' already exists, skipping creation." -ForegroundColor Yellow
    } else {
        & (Join-Path $BinDir "kind.exe") create cluster --config $configFile --wait 90s
        if ($LASTEXITCODE -ne 0) { throw "Failed to create cluster $cName" }
    }

    $nodeCtr = "$cName-control-plane"
    $dockerIp = (& docker inspect $nodeCtr --format "{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}").Trim()

    $topology += [PSCustomObject]@{
        Index = $cfg.Index
        Name = $cName
        Context = "kind-$cName"
        Container = $nodeCtr
        DockerIP = $dockerIp
        ApiPort = $cfg.ApiPort
        HttpPort = $cfg.HttpPort
        HttpsPort = $cfg.HttpsPort
        NodePort = $cfg.NodePort
        PodSubnet = $cfg.PodSubnet
        SvcSubnet = $cfg.SvcSubnet
    }
}

# Configure Inter-Cluster Kernel Routes
Write-Host "`n=== Establishing Inter-Cluster Kernel Routing (Docker Bridge) ===" -ForegroundColor Cyan
foreach ($src in $topology) {
    foreach ($dst in $topology) {
        if ($src.Name -ne $dst.Name) {
            try { & docker exec $src.Container ip route replace $dst.PodSubnet via $dst.DockerIP dev eth0 2>&1 | Out-Null } catch {}
            try { & docker exec $src.Container ip route replace $dst.SvcSubnet via $dst.DockerIP dev eth0 2>&1 | Out-Null } catch {}
        }
    }
}
Write-Host "`u{2713} Inter-cluster static routes active across all nodes." -ForegroundColor Green

# CoreDNS Cross-Cluster Mesh Discovery
Write-Host "`n=== Configuring Cross-Cluster Mesh DNS Resolution ===" -ForegroundColor Cyan
$hostsEntries = ""
foreach ($node in $topology) {
    $hostsEntries += "        $($node.DockerIP) $($node.Container) $($node.Name).mesh`n"
}

foreach ($node in $topology) {
    $context = $node.Context
    $corefile = & (Join-Path $BinDir "kubectl.exe") --context $context get configmap coredns -n kube-system -o jsonpath='{.data.Corefile}' 2>$null
    if ($corefile -and ($corefile -notmatch "\.mesh")) {
        $replacement = @"
        hosts {
$hostsEntries            fallthrough
        }
        kubernetes cluster.local
"@
        $updatedCorefile = $corefile -replace "kubernetes cluster\.local", $replacement
        $cmYaml = @"
apiVersion: v1
kind: ConfigMap
metadata:
  name: coredns
  namespace: kube-system
data:
  Corefile: |
$(($updatedCorefile -split "`n" | ForEach-Object { "    $_" }) -join "`n")
"@
        $cmYaml | & (Join-Path $BinDir "kubectl.exe") --context $context apply -f - 2>$null
        & (Join-Path $BinDir "kubectl.exe") --context $context rollout restart -n kube-system deployment/coredns 2>$null | Out-Null
    }
}
Write-Host "`u{2713} Cross-cluster DNS discovery (*.mesh) configured in CoreDNS." -ForegroundColor Green

# Optional Zarf Initialization
if ($InitZarf -ne "none") {
    Write-Host "`n=== Initializing Zarf Packages ===" -ForegroundColor Cyan
    if ($InitZarf -eq "first") {
        $firstCluster = $topology[0].Name
        Write-Host "Initializing Zarf on primary management cluster: $firstCluster ..."
        & (Join-Path $BinDir "kubectl.exe") config use-context "kind-$firstCluster" | Out-Null
        & (Join-Path $ScriptDir "03-init-zarf.ps1")
    } elseif ($InitZarf -eq "all") {
        foreach ($node in $topology) {
            Write-Host "Initializing Zarf on cluster: $($node.Name) ..."
            & (Join-Path $BinDir "kubectl.exe") config use-context "kind-$($node.Name)" | Out-Null
            & (Join-Path $ScriptDir "03-init-zarf.ps1")
        }
    }
}

# Output Topology Summary Table
Write-Host "`n==============================================================================================================" -ForegroundColor Green
Write-Host "                                  AIRGAP MULTI-CLUSTER TOPOLOGY MAP                                           " -ForegroundColor Green
Write-Host "==============================================================================================================" -ForegroundColor Green
$topology | Format-Table -Property @(
    @{Label="Cluster"; Expression={$_.Name}; Width=12},
    @{Label="Context"; Expression={$_.Context}; Width=14},
    @{Label="Node Docker IP"; Expression={$_.DockerIP}; Width=16},
    @{Label="API Port"; Expression={$_.ApiPort}; Width=10},
    @{Label="HTTP Port"; Expression={$_.HttpPort}; Width=11},
    @{Label="HTTPS Port"; Expression={$_.HttpsPort}; Width=12},
    @{Label="NodePort"; Expression={$_.NodePort}; Width=10},
    @{Label="Pod Subnet"; Expression={$_.PodSubnet}; Width=15}
)

Write-Host "Cross-Cluster Communication:" -ForegroundColor Cyan
Write-Host "  1. DNS Mesh Address  : <cluster-name>.mesh  (e.g., http://$($topology[0].Name).mesh:80)"
Write-Host "  2. NodePort Access   : <cluster-name>-control-plane:<nodePort>"
Write-Host "  3. Direct Pod IP     : Pods route directly to Pod IPs across clusters over Docker bridge"
Write-Host "  4. Workstation/Host  : Access clusters locally at http://localhost:<HTTP-Port>"
Write-Host ""
Write-Host "Switch Active Context : kubectl config use-context kind-<cluster-name>"
$clusterNamesJoined = ($topology.Name | ForEach-Object { "'$_'" }) -join ', '
Write-Host "Teardown Clusters     : .\scripts\multi-cluster-down.ps1 -Clusters @($clusterNamesJoined)"
Write-Host "==============================================================================================================" -ForegroundColor Green

