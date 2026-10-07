# Native tools (kind, zarf, docker) log to stderr, which Windows PowerShell 5.1 turns into
# terminating errors under "Stop". Cmdlets still stop on error; native calls check exit codes.
$ErrorActionPreference = "Continue"
$PSDefaultParameterValues["*:ErrorAction"] = "Stop"

$RootDir = Split-Path -Parent $PSScriptRoot
$BinDir = Join-Path $RootDir "bin"
$env:PATH = "$BinDir;$env:PATH"

$NodeImage = "kindest/node:v1.37.0"
$NodeImageTar = Join-Path $RootDir "images\kindest-node-v1.37.0.tar"
$ZarfInitPkg = Join-Path $RootDir "zarf-packages\zarf-init-amd64-v0.87.0.tar.zst"
$GenDir = Join-Path $RootDir "configs\generated"

function Assert-ExitCode([string]$What) {
    if ($LASTEXITCODE -ne 0) { throw "$What failed (exit code $LASTEXITCODE)" }
}

function Test-NativeCommand([scriptblock]$Command) {
    & $Command *> $null
    $LASTEXITCODE -eq 0
}

function Get-ContainerCli {
    foreach ($cli in "docker", "podman") {
        if (Get-Command $cli -ErrorAction SilentlyContinue) { return $cli }
    }
    throw "Neither docker nor podman found in PATH."
}

function Get-KindClusters {
    @(& kind get clusters 2>$null | Where-Object { $_ })
}

function Get-GeneratedClusters {
    if (-not (Test-Path $GenDir)) { return @() }
    @(Get-ChildItem -Path $GenDir -Filter "kind-*.yaml" | ForEach-Object { $_.BaseName.Substring(5) })
}

function Split-Names([string[]]$Names) {
    @($Names | ForEach-Object { $_ -split "," } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
}
