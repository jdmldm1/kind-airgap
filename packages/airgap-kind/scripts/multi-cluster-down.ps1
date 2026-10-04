[CmdletBinding()]
param(
    [string[]]$Clusters = @(),
    [string]$Archive = "",
    [switch]$All
)

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RootDir = Split-Path -Parent $ScriptDir
$BinDir = Join-Path $RootDir "bin"
$env:PATH = "$BinDir;$env:PATH"

if (-not [string]::IsNullOrEmpty($Archive)) {
    $archivePath = Resolve-Path $Archive -ErrorAction Stop
    $archiveName = [System.IO.Path]::GetFileNameWithoutExtension($archivePath)
    $extractDir = Join-Path $RootDir "configs\imported\$archiveName"
    if (Test-Path $extractDir) {
        $yamlFiles = Get-ChildItem -Path $extractDir -Recurse -File | Where-Object { $_.Extension -in @(".yaml", ".yml") }
        $Clusters = @()
        foreach ($f in $yamlFiles) {
            $content = Get-Content -Raw $f.FullName
            $cName = if ($content -match "(?m)^\s*name:\s*([^\s#]+)") { $matches[1] } else { [System.IO.Path]::GetFileNameWithoutExtension($f.Name) }
            $Clusters += $cName
        }
    }
}

if ($All -or ($Clusters.Count -eq 0)) {
    $existing = try { (& (Join-Path $BinDir "kind.exe") get clusters 2>$null) } catch { @() }
    if ($existing) {
        $Clusters = @($existing)
    }
}

if ($Clusters.Count -eq 0) {
    Write-Host "No active Kind clusters found to delete."
    exit 0
}

Write-Host "=== Deleting Kind Clusters: $($Clusters -join ', ') ===" -ForegroundColor Yellow
foreach ($c in $Clusters) {
    Write-Host "Deleting cluster: $c ..."
    & (Join-Path $BinDir "kind.exe") delete cluster --name $c
}

$GenDir = Join-Path $RootDir "configs\generated"
if (Test-Path $GenDir) {
    Remove-Item -Recurse -Force $GenDir -ErrorAction SilentlyContinue
}
Write-Host "`u{2713} All specified clusters deleted cleanly." -ForegroundColor Green
