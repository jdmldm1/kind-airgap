param(
    [string]$ClusterName = "airgap-cluster",
    [string]$ConfigFile = ""
)
. (Join-Path $PSScriptRoot "scripts\common.ps1")
$scripts = Join-Path $PSScriptRoot "scripts"

& (Join-Path $scripts "01-load-images.ps1")
& (Join-Path $scripts "02-create-cluster.ps1") -ClusterName $ClusterName -ConfigFile $ConfigFile
& (Join-Path $scripts "03-init-zarf.ps1")

Write-Host ""
Write-Host "Cluster '$ClusterName' is ready and Zarf is initialized."
Write-Host "Bundled tools: `$env:PATH = `"$(Join-Path $PSScriptRoot 'bin');`$env:PATH`""
Write-Host "Persist PATH:  .\install-path.ps1"
Write-Host "Tear down:    .\teardown.ps1 -ClusterName $ClusterName"
