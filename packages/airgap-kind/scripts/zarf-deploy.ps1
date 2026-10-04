[CmdletBinding()]
param()

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RootDir = Split-Path -Parent $ScriptDir
$BinDir = Join-Path $RootDir "bin"
$env:PATH = "$BinDir;$env:PATH"

$ClusterName = if ($env:ZARF_VAR_CLUSTER_NAME) { $env:ZARF_VAR_CLUSTER_NAME } else { "airgap-cluster" }
$ClusterCount = if ($env:ZARF_VAR_CLUSTER_COUNT) { [int]$env:ZARF_VAR_CLUSTER_COUNT } else { 1 }
$BaseApiPort = if ($env:ZARF_VAR_BASE_API_PORT) { [int]$env:ZARF_VAR_BASE_API_PORT } else { 6441 }
$BaseHttpPort = if ($env:ZARF_VAR_BASE_HTTP_PORT) { [int]$env:ZARF_VAR_BASE_HTTP_PORT } else { 8081 }
$BaseHttpsPort = if ($env:ZARF_VAR_BASE_HTTPS_PORT) { [int]$env:ZARF_VAR_BASE_HTTPS_PORT } else { 8441 }

Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host "      Zarf Airgap Kind Cluster Provisioner Hook           " -ForegroundColor Cyan
Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host "Cluster Name  : $ClusterName"
Write-Host "Cluster Count : $ClusterCount"
Write-Host "Base API Port : $BaseApiPort"
Write-Host "Base HTTP Port: $BaseHttpPort"
Write-Host "==========================================================" -ForegroundColor Cyan

$ConfigsArchive = if ($env:ZARF_VAR_CONFIGS_ARCHIVE) { $env:ZARF_VAR_CONFIGS_ARCHIVE } else { "" }

if (-not [string]::IsNullOrEmpty($ConfigsArchive)) {
    Write-Host "Provisioning clusters from archive: $ConfigsArchive ..." -ForegroundColor Cyan
    & (Join-Path $ScriptDir "multi-cluster-up.ps1") `
        -Archive $ConfigsArchive `
        -BaseApiPort $BaseApiPort `
        -BaseHttpPort $BaseHttpPort `
        -BaseHttpsPort $BaseHttpsPort
} elseif ($ClusterCount -gt 1) {
    Write-Host "Provisioning $ClusterCount interconnected clusters via multi-cluster mesh..." -ForegroundColor Cyan
    & (Join-Path $ScriptDir "multi-cluster-up.ps1") `
        -Count $ClusterCount `
        -BaseApiPort $BaseApiPort `
        -BaseHttpPort $BaseHttpPort `
        -BaseHttpsPort $BaseHttpsPort
} else {
    Write-Host "Provisioning single standalone airgap Kind cluster: $ClusterName ..." -ForegroundColor Cyan
    & (Join-Path $ScriptDir "01-load-images.ps1")
    & (Join-Path $ScriptDir "02-create-cluster.ps1") -ClusterName $ClusterName -ConfigFile (Join-Path $RootDir "configs\kind-cluster.yaml")
}

Write-Host ""
Write-Host "==========================================================" -ForegroundColor Green
Write-Host "  `u{2713} Kind Cluster Provisioning via Zarf Complete!          " -ForegroundColor Green
Write-Host "==========================================================" -ForegroundColor Green
Write-Host "You can now initialize Zarf on your new cluster using:"
Write-Host "  zarf init --confirm"
Write-Host "==========================================================" -ForegroundColor Green
