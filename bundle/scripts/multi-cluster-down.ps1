param(
    [string[]]$Clusters = @(),
    [string]$Archive = "",
    [switch]$All
)
. (Join-Path $PSScriptRoot "common.ps1")

$Clusters = Split-Names $Clusters
if ($All) {
    $Clusters = Get-KindClusters
} elseif ($Archive) {
    $archiveName = [System.IO.Path]::GetFileNameWithoutExtension($Archive) -replace '\.tar$', ''
    $dir = Join-Path $RootDir "configs\imported\$archiveName"
    if (-not (Test-Path $dir)) { throw "No imported configs for $Archive" }
    $Clusters = @(Get-ChildItem -Path $dir -Recurse -File | Where-Object { $_.Extension -in ".yaml", ".yml" } | ForEach-Object {
        if ([System.IO.File]::ReadAllText($_.FullName) -match '(?m)^name:\s*([^\s#]+)') { $Matches[1] } else { $_.BaseName }
    })
}
if ($Clusters.Count -eq 0) { $Clusters = Get-GeneratedClusters }
if ($Clusters.Count -eq 0) {
    Write-Host "No clusters to delete."
    return
}

foreach ($name in $Clusters) {
    & kind delete cluster --name $name
    Assert-ExitCode "kind delete cluster $name"
    Remove-Item -Force -ErrorAction SilentlyContinue (Join-Path $GenDir "kind-$name.yaml")
}
if ((Test-Path $GenDir) -and (Get-GeneratedClusters).Count -eq 0) { Remove-Item -Recurse -Force $GenDir }
