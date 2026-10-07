. (Join-Path $PSScriptRoot "common.ps1")

if (-not (Test-Path $ZarfInitPkg)) { throw "Zarf init package not found: $ZarfInitPkg" }
& zarf init $ZarfInitPkg --confirm @args
Assert-ExitCode "zarf init"
