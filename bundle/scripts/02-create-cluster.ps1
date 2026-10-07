param(
    [string]$ClusterName = "airgap-cluster",
    [string]$ConfigFile = ""
)
. (Join-Path $PSScriptRoot "common.ps1")

if (-not $ConfigFile) { $ConfigFile = Join-Path $RootDir "configs\kind-cluster.yaml" }

if ((Get-KindClusters) -contains $ClusterName) {
    Write-Host "Cluster '$ClusterName' already exists."
} else {
    & kind create cluster --name $ClusterName --config $ConfigFile --image $NodeImage
    Assert-ExitCode "kind create cluster"
}
& kubectl config use-context "kind-$ClusterName" | Out-Null
Assert-ExitCode "kubectl config use-context"
& kubectl --context "kind-$ClusterName" wait --for=condition=Ready nodes --all --timeout=180s
Assert-ExitCode "kubectl wait"
