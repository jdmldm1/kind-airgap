[CmdletBinding()]
param()

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RootDir = Split-Path -Parent $ScriptDir
$ImageTar = Join-Path $RootDir "images\kindest-node-v1.37.0.tar"

Write-Host "=== [1/3] Loading Kind node container image ===" -ForegroundColor Cyan
if (-not (Test-Path $ImageTar)) {
    Write-Error "Kind node image not found at $ImageTar"
    exit 1
}

$ContainerCli = $null
if (Get-Command docker -ErrorAction SilentlyContinue) {
    $ContainerCli = "docker"
} elseif (Get-Command podman -ErrorAction SilentlyContinue) {
    $ContainerCli = "podman"
} else {
    Write-Error "Neither Docker nor Podman was found in PATH. Please start Docker Desktop or Podman."
    exit 1
}

Write-Host "Using container runtime: $ContainerCli"
Write-Host "Loading image: $ImageTar ..."
& $ContainerCli load -i $ImageTar
if ($LASTEXITCODE -ne 0) {
    Write-Error "Failed to load image into $ContainerCli"
    exit $LASTEXITCODE
}

& $ContainerCli tag kindest/node:v1.37.0 kindest/node:v1.37.0 2>$null
Write-Host "`u{2713} Kind node image successfully loaded into $ContainerCli" -ForegroundColor Green
