param(
    [switch]$Remove
)
$ErrorActionPreference = "Stop"
$bin = (Resolve-Path (Join-Path $PSScriptRoot "bin")).Path

$userPath = [Environment]::GetEnvironmentVariable("Path", "User")
$entries = @($userPath -split ";" | Where-Object { $_ -and ($_.TrimEnd("\") -ne $bin.TrimEnd("\")) })

if ($Remove) {
    [Environment]::SetEnvironmentVariable("Path", ($entries -join ";"), "User")
    Write-Host "Removed $bin from your user PATH. Open a new terminal for it to take effect."
} else {
    [Environment]::SetEnvironmentVariable("Path", (($bin) + ";" + ($entries -join ";")).TrimEnd(";"), "User")
    Write-Host "Added $bin to your user PATH (kind, kubectl, zarf)."
    Write-Host "Open a new terminal for it to take effect."
}
