[CmdletBinding()]
param(
    [Parameter(ValueFromRemainingArguments=$true)]
    [string[]]$ExtraArgs
)

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RootDir = Split-Path -Parent $ScriptDir
$BinDir = Join-Path $RootDir "bin"
$env:PATH = "$BinDir;$env:PATH"

$InitPkg = Join-Path $RootDir "zarf-packages\zarf-init-amd64-v0.87.0.tar.zst"

Write-Host "=== [3/3] Initializing Zarf in Airgap Cluster ===" -ForegroundColor Cyan
if (-not (Test-Path $InitPkg)) {
    Write-Error "Zarf init package not found at $InitPkg"
    exit 1
}

Write-Host "Deploying Zarf init package into active Kubernetes cluster..."
& (Join-Path $BinDir "zarf.exe") init $InitPkg --confirm $ExtraArgs
if ($LASTEXITCODE -ne 0) {
    Write-Error "Zarf initialization failed"
    exit $LASTEXITCODE
}

Write-Host "`u{2713} Zarf successfully initialized!" -ForegroundColor Green
& (Join-Path $BinDir "zarf.exe") package list
