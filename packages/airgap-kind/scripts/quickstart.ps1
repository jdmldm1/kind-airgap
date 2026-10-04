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

Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host "    Airgap Kind & Zarf Standalone Quickstart Bootstrap   " -ForegroundColor Cyan
Write-Host "==========================================================" -ForegroundColor Cyan

& (Join-Path $ScriptDir "01-load-images.ps1")
& (Join-Path $ScriptDir "02-create-cluster.ps1") -ClusterName $ClusterName -ConfigFile $ConfigFile
& (Join-Path $ScriptDir "03-init-zarf.ps1")

Write-Host ""
Write-Host "==========================================================" -ForegroundColor Green
Write-Host "  `u{2713} Bootstrap Complete! Cluster and Zarf Ready for Use    " -ForegroundColor Green
Write-Host "==========================================================" -ForegroundColor Green
Write-Host "Tools available in: $BinDir"
Write-Host ""
Write-Host "To add tools to your current PowerShell session:"
Write-Host "  `$env:PATH = `"$BinDir;`$env:PATH`""
Write-Host ""
Write-Host "To interact with your cluster:"
Write-Host "  kubectl get nodes"
Write-Host "  kubectl get pods -A"
Write-Host "  zarf package list"
Write-Host ""
Write-Host "To retrieve internal Zarf credentials (registry, etc.):"
Write-Host "  zarf tools get-creds"
Write-Host ""
Write-Host "To tear down the cluster:"
Write-Host "  .\scripts\teardown.ps1 -ClusterName $ClusterName"
Write-Host "==========================================================" -ForegroundColor Green
