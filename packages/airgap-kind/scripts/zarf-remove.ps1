[CmdletBinding()]
param()

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RootDir = Split-Path -Parent $ScriptDir
$BinDir = Join-Path $RootDir "bin"
$env:PATH = "$BinDir;$env:PATH"

$ClusterName = if ($env:ZARF_VAR_CLUSTER_NAME) { $env:ZARF_VAR_CLUSTER_NAME } else { "airgap-cluster" }
$ClusterCount = if ($env:ZARF_VAR_CLUSTER_COUNT) { [int]$env:ZARF_VAR_CLUSTER_COUNT } else { 1 }

Write-Host "=== Tearing down Kind cluster(s) provisioned by Zarf ===" -ForegroundColor Yellow
if ($ClusterCount -gt 1) {
    & (Join-Path $ScriptDir "multi-cluster-down.ps1") -All
} else {
    & (Join-Path $ScriptDir "teardown.ps1") -ClusterName $ClusterName
}
Write-Host "`u{2713} Teardown complete." -ForegroundColor Green
