param([string[]]$Clusters = @())
. (Join-Path $PSScriptRoot "common.ps1")

$Clusters = Split-Names $Clusters
if ($Clusters.Count -eq 0) { $Clusters = Get-GeneratedClusters }
if ($Clusters.Count -lt 2) { throw "Need at least two clusters to test (found: $($Clusters -join ', '))." }

$cli = Get-ContainerCli
$failed = $false

function Write-Result([string]$Label, [bool]$Ok) {
    if ($Ok) { Write-Host "PASS  $Label" -ForegroundColor Green }
    else { Write-Host "FAIL  $Label" -ForegroundColor Red; $script:failed = $true }
}

# Runs a TCP connect from a pod in $From, using an image that ships inside the node.
function Test-PodConnect([string]$From, [string]$TargetHost, [int]$Port) {
    $ctx = "kind-$From"
    $pod = "mesh-probe-$(Get-Random -Maximum 99999)"
    $image = & $cli exec "$From-control-plane" crictl images | Where-Object { $_ -match 'local-path-helper' } |
        Select-Object -First 1 | ForEach-Object { $f = -split $_; "$($f[0]):$($f[1])" }
    & kubectl --context $ctx run $pod "--image=$image" --image-pull-policy=Never --restart=Never `
        --labels=zarf.dev/agent=ignore --command -- sh -c "exec 3<>/dev/tcp/$TargetHost/$Port" | Out-Null
    $phase = ""
    for ($i = 0; $i -lt 60 -and $phase -notin "Succeeded", "Failed"; $i++) {
        Start-Sleep -Seconds 2
        $phase = & kubectl --context $ctx get pod $pod -o jsonpath='{.status.phase}'
    }
    & kubectl --context $ctx delete pod $pod --wait=false | Out-Null
    $phase -eq "Succeeded"
}

function Test-HostApi([string]$Name) {
    $port = ((& $cli port "$Name-control-plane" 6443/tcp) | Select-Object -First 1) -replace '^0\.0\.0\.0', '127.0.0.1'
    $out = & curl.exe -sk -m 5 "https://$port/version"
    "$out" -match "gitVersion"
}

foreach ($name in $Clusters) {
    & kubectl --context "kind-$name" -n kube-system rollout status deployment/coredns --timeout=120s | Out-Null
    Assert-ExitCode "Waiting for CoreDNS on $name"
}

foreach ($src in $Clusters) {
    foreach ($dst in $Clusters) {
        if ($src -eq $dst) { continue }
        $dnsIp = & kubectl --context "kind-$dst" -n kube-system get svc kube-dns -o jsonpath='{.spec.clusterIP}'
        $dnsPod = (-split (& kubectl --context "kind-$dst" -n kube-system get endpointslices -l kubernetes.io/service-name=kube-dns -o jsonpath='{.items[0].endpoints[?(@.conditions.ready==true)].addresses[0]}'))[0]
        Write-Result "$src -> $dst.mesh:6443 (mesh DNS)" (Test-PodConnect $src "$dst.mesh" 6443)
        Write-Result "$src -> $dst pod ${dnsPod}:53" (Test-PodConnect $src $dnsPod 53)
        Write-Result "$src -> $dst service ${dnsIp}:53" (Test-PodConnect $src $dnsIp 53)
    }
    Write-Result "host -> $src API server" (Test-HostApi $src)
}

if ($failed) { exit 1 }
