. (Join-Path $PSScriptRoot "common.ps1")

$cli = Get-ContainerCli
if (Test-NativeCommand { & $cli image inspect $NodeImage }) {
    Write-Host "$NodeImage already loaded in $cli."
    return
}
if (-not (Test-Path $NodeImageTar)) { throw "Node image not found: $NodeImageTar" }
Write-Host "Loading $NodeImage into $cli..."
& $cli load -i $NodeImageTar
Assert-ExitCode "$cli load"
