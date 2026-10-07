. (Join-Path $PSScriptRoot "common.ps1")

function Get-Var([string]$Name, $Default) {
    $v = [Environment]::GetEnvironmentVariable("ZARF_VAR_$Name")
    if ($v) { $v } else { $Default }
}

$ports = @{
    BaseApiPort   = [int](Get-Var "BASE_API_PORT" 6441)
    BaseHttpPort  = [int](Get-Var "BASE_HTTP_PORT" 8081)
    BaseHttpsPort = [int](Get-Var "BASE_HTTPS_PORT" 8441)
}
$archive = Get-Var "CONFIGS_ARCHIVE" ""
$count = [int](Get-Var "CLUSTER_COUNT" 1)

if ($archive) {
    & (Join-Path $PSScriptRoot "multi-cluster-up.ps1") -Archive $archive @ports
} elseif ($count -gt 1) {
    & (Join-Path $PSScriptRoot "multi-cluster-up.ps1") -Count $count @ports
} else {
    $name = Get-Var "CLUSTER_NAME" "airgap-cluster"
    $config = Join-Path $GenDir "kind-$name.yaml"
    New-Item -ItemType Directory -Force -Path $GenDir | Out-Null
    Copy-Item (Join-Path $RootDir "configs\kind-cluster.yaml") $config
    & (Join-Path $PSScriptRoot "01-load-images.ps1")
    & (Join-Path $PSScriptRoot "02-create-cluster.ps1") -ClusterName $name -ConfigFile $config
}
