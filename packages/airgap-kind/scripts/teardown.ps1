[CmdletBinding()]
param(
    [string]$ClusterName = "airgap-cluster"
)

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RootDir = Split-Path -Parent $ScriptDir
$BinDir = Join-Path $RootDir "bin"
$env:PATH = "$BinDir;$env:PATH"

Write-Host "Deleting Kind cluster '$ClusterName'..." -ForegroundColor Yellow
& (Join-Path $BinDir "kind.exe") delete cluster --name $ClusterName
Write-Host "`u{2713} Kind cluster '$ClusterName' deleted." -ForegroundColor Green
