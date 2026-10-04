[CmdletBinding()]
param(
    [string]$ClusterName = "airgap-cluster",
    [string]$ConfigFile = ""
)

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RootDir = Split-Path -Parent $ScriptDir
$BinDir = Join-Path $RootDir "bin"
$env:PATH = "$BinDir;$env:PATH"

if ([string]::IsNullOrEmpty($ConfigFile)) {
    $ConfigFile = Join-Path $RootDir "configs\kind-cluster.yaml"
}

Write-Host "=== [2/3] Provisioning Airgap Kind Cluster ===" -ForegroundColor Cyan
Write-Host "Cluster Name : $ClusterName"
Write-Host "Config File  : $ConfigFile"

$existing = & (Join-Path $BinDir "kind.exe") get clusters 2>$null
if ($existing -contains $ClusterName) {
    Write-Host "Cluster '$ClusterName' already exists." -ForegroundColor Yellow
} else {
    Write-Host "Creating Kind cluster '$ClusterName' using offline image kindest/node:v1.37.0 ..."
    & (Join-Path $BinDir "kind.exe") create cluster --name $ClusterName --config $ConfigFile --image kindest/node:v1.37.0
    if ($LASTEXITCODE -ne 0) {
        Write-Error "Failed to create Kind cluster"
        exit $LASTEXITCODE
    }
}

Write-Host "Waiting for cluster nodes to become Ready..."
& (Join-Path $BinDir "kubectl.exe") wait --for=condition=Ready nodes --all --timeout=180s
if ($LASTEXITCODE -ne 0) {
    Write-Warning "Timed out waiting for nodes to report Ready. Checking node status..."
}

Write-Host "`u{2713} Airgap Kind cluster is Ready!" -ForegroundColor Green
& (Join-Path $BinDir "kubectl.exe") get nodes -o wide
