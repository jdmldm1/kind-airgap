# End-to-end test of dist\ on Windows: creates Kind clusters and deletes them on exit.
$ErrorActionPreference = "Continue"
$PSDefaultParameterValues["*:ErrorAction"] = "Stop"

$Root = Split-Path -Parent $PSScriptRoot
$Dist = Join-Path $Root "dist"
$Work = Join-Path ([System.IO.Path]::GetTempPath()) "kind-box-e2e-$(Get-Random)"
$Bundle = Join-Path $Work "airgap-kind-zarf-windows-amd64"
$ZarfPkg = (Get-ChildItem (Join-Path $Dist "zarf-package-airgap-kind-amd64-*.tar.zst")).FullName
$Clusters = "e2e-single", "e2e-a", "e2e-b", "e2e-zarf", "cluster-1", "cluster-2"

function Step([string]$Name) { Write-Host "`n== $Name" -ForegroundColor Cyan }

function Invoke-Checked([string]$What, [scriptblock]$Command) {
    & $Command
    if ($LASTEXITCODE -ne 0) { throw "$What failed (exit code $LASTEXITCODE)" }
}

function Get-ClusterName {
    @(& kind get clusters 2>$null | Where-Object { $_ })
}

function Assert([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw "FAIL: $Message" }
}

New-Item -ItemType Directory -Force -Path $Work | Out-Null
Invoke-Checked "Extracting bundle" { & "$env:SystemRoot\System32\tar.exe" -xzf (Join-Path $Dist "airgap-kind-zarf-windows-amd64.tar.gz") -C $Work }
$env:PATH = "$Bundle\bin;$env:PATH"
foreach ($c in $Clusters) { Assert ((Get-ClusterName) -notcontains $c) "cluster $c already exists; delete it first" }

try {
    Step "Bundle checksums"
    foreach ($line in Get-Content (Join-Path $Bundle "sha256sums.txt")) {
        $sha, $rel = $line -split "  ", 2
        Assert ((Get-FileHash -Algorithm SHA256 (Join-Path $Bundle $rel)).Hash.ToLower() -eq $sha) "checksum mismatch: $rel"
    }

    Step "Quickstart (batch launcher)"
    Invoke-Checked "quickstart.bat" { & cmd /c "`"$Bundle\quickstart.bat`" -ClusterName e2e-single" }
    Invoke-Checked "Zarf deployments ready" { & kubectl --context kind-e2e-single -n zarf wait --for=condition=Available deployment --all --timeout=180s }
    Invoke-Checked "teardown.bat" { & cmd /c "`"$Bundle\teardown.bat`" -ClusterName e2e-single" }

    Step "Multi-cluster from archive"
    $configs = Join-Path $Work "configs"
    New-Item -ItemType Directory -Force -Path $configs | Out-Null
    foreach ($n in "e2e-a", "e2e-b") {
        [System.IO.File]::WriteAllText((Join-Path $configs "$n.yaml"), "kind: Cluster`napiVersion: kind.x-k8s.io/v1alpha4`nname: $n`nnodes:`n- role: control-plane`n")
    }
    $archive = Join-Path $Work "configs.zip"
    Compress-Archive -Path (Join-Path $configs "*") -DestinationPath $archive
    Invoke-Checked "multi-cluster.bat up" { & cmd /c "`"$Bundle\multi-cluster.bat`" up -Archive `"$archive`" -BaseApiPort 7441 -BaseHttpPort 7081 -BaseHttpsPort 7541" }
    Invoke-Checked "multi-cluster test" { & (Join-Path $Bundle "multi-cluster.ps1") test }
    & (Join-Path $Bundle "multi-cluster.ps1") down -Archive $archive
    Assert ((Get-ClusterName | Where-Object { $_ -in "e2e-a", "e2e-b" }).Count -eq 0) "archive clusters not deleted"

    Step "Zarf package: single cluster"
    $zarfDir = Join-Path $Work "zarf-single"
    New-Item -ItemType Directory -Force -Path $zarfDir | Out-Null
    Push-Location $zarfDir
    try {
        Invoke-Checked "zarf package deploy" { & zarf package deploy $ZarfPkg --set CLUSTER_NAME=e2e-zarf --confirm }
        Assert ((Get-ClusterName) -contains "e2e-zarf") "e2e-zarf not created"
        Invoke-Checked "zarf package remove" { & zarf package remove $ZarfPkg --confirm }
        Assert ((Get-ClusterName) -notcontains "e2e-zarf") "e2e-zarf not deleted"
    } finally { Pop-Location }

    Step "Zarf package: two clusters"
    $zarfDir = Join-Path $Work "zarf-mesh"
    New-Item -ItemType Directory -Force -Path $zarfDir | Out-Null
    Push-Location $zarfDir
    try {
        Invoke-Checked "zarf package deploy" {
            & zarf package deploy $ZarfPkg --set CLUSTER_COUNT=2 --set BASE_API_PORT=7441 --set BASE_HTTP_PORT=7081 --set BASE_HTTPS_PORT=7541 --confirm
        }
        Invoke-Checked "multi-cluster test" { & (Join-Path $zarfDir "kind-env\scripts\multi-cluster-test.ps1") }
        Invoke-Checked "zarf package remove" { & zarf package remove $ZarfPkg --confirm }
        Assert ((Get-ClusterName | Where-Object { $_ -in "cluster-1", "cluster-2" }).Count -eq 0) "zarf mesh clusters not deleted"
    } finally { Pop-Location }

    Step "All end-to-end tests passed"
} finally {
    foreach ($c in Get-ClusterName) {
        if ($c -in $Clusters) { & kind delete cluster --name $c }
    }
    Remove-Item -Recurse -Force $Work -ErrorAction SilentlyContinue
}
