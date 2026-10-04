[CmdletBinding()]
param()

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RootDir = Split-Path -Parent $ScriptDir
$BinDir = Join-Path $RootDir "bin"
$env:PATH = "$BinDir;$env:PATH"

$clusters = @(& (Join-Path $BinDir "kind.exe") get clusters 2>$null)
if ($clusters.Count -lt 2) {
    Write-Error "At least two Kind clusters are required to test cross-cluster communication. Found: $($clusters -join ', ')"
    exit 1
}

Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host "    Running Multi-Cluster Cross-Connectivity Tests        " -ForegroundColor Cyan
Write-Host "==========================================================" -ForegroundColor Cyan

$c1 = $clusters[0]
$c2 = $clusters[1]
$ctr1 = "$c1-control-plane"
$ctr2 = "$c2-control-plane"

Write-Host "Testing Cluster 1 ($c1) <---> Cluster 2 ($c2)"

Write-Host -NoNewline "1. DNS Resolution of $c2.mesh from $c1: "
$res = & docker exec $ctr1 getent hosts "$c2.mesh" 2>$null
if ($res) {
    Write-Host "`u{2713} PASS ($res)" -ForegroundColor Green
} else {
    Write-Host "✗ FAIL" -ForegroundColor Red
}

Write-Host -NoNewline "2. API Server Reachability ($c1 -> $c2`:6443): "
$apiTest1 = & docker exec $ctr1 curl -sk -m 3 "https://$ctr2`:6443/version" 2>$null
if ($apiTest1 -match "major") {
    Write-Host "`u{2713} PASS (HTTP 200 OK)" -ForegroundColor Green
} else {
    Write-Host "✗ FAIL" -ForegroundColor Red
}

Write-Host -NoNewline "3. Reverse API Server Reachability ($c2 -> $c1`:6443): "
$apiTest2 = & docker exec $ctr2 curl -sk -m 3 "https://$ctr1`:6443/version" 2>$null
if ($apiTest2 -match "major") {
    Write-Host "`u{2713} PASS (HTTP 200 OK)" -ForegroundColor Green
} else {
    Write-Host "✗ FAIL" -ForegroundColor Red
}

Write-Host -NoNewline "4. Host Port Access from Host Workstation: "
$port1 = (& docker inspect $ctr1 --format '{{(index (index .NetworkSettings.Ports "6443/tcp") 0).HostPort}}').Trim()
$port2 = (& docker inspect $ctr2 --format '{{(index (index .NetworkSettings.Ports "6443/tcp") 0).HostPort}}').Trim()

$hostTest1 = & curl.exe -sk -m 3 "https://127.0.0.1:$port1/version" 2>$null
$hostTest2 = & curl.exe -sk -m 3 "https://127.0.0.1:$port2/version" 2>$null

if (($hostTest1 -match "major") -and ($hostTest2 -match "major")) {
    Write-Host "`u{2713} PASS (Host Ports: 127.0.0.1:$port1 & 127.0.0.1:$port2)" -ForegroundColor Green
} else {
    Write-Host "✗ FAIL" -ForegroundColor Red
}

Write-Host "==========================================================" -ForegroundColor Green
Write-Host "  `u{2713} Multi-Cluster Cross-Communication Tests Completed!    " -ForegroundColor Green
Write-Host "==========================================================" -ForegroundColor Green
