param([string]$ClusterName = "airgap-cluster")
. (Join-Path $PSScriptRoot "scripts\common.ps1")

& kind delete cluster --name $ClusterName
Assert-ExitCode "kind delete cluster"
