$ErrorActionPreference = "Stop"

$downloads = @(
    @{
        Url = "https://github.com/kubernetes-sigs/kind/releases/download/v0.33.0/kind-linux-amd64"
        Path = "downloads\kind-linux-amd64"
        Sha256 = "aee6151561422756b764a4ae28e7f44cda5af5a9eead3cc9985112b1de8d8e0d"
    },
    @{
        Url = "https://github.com/kubernetes-sigs/kind/releases/download/v0.33.0/kind-windows-amd64"
        Path = "downloads\kind-windows-amd64.exe"
        Sha256 = "4b22adaa135368c5a465d56bbd8e520cbea87272a06ca00b6078e7b81515c9fc"
    },
    @{
        Url = "https://dl.k8s.io/release/v1.37.1/bin/linux/amd64/kubectl"
        Path = "downloads\kubectl-linux-amd64"
        Sha256 = "65691ff77eb6fa44c908b77a1082c9f092c3b9733b5cefabec0d1104890e21a8"
    },
    @{
        Url = "https://dl.k8s.io/release/v1.37.1/bin/windows/amd64/kubectl.exe"
        Path = "downloads\kubectl-windows-amd64.exe"
        Sha256 = "14b93c4916a6f37a06fbc1f46b0a1d2404c4f9741be09f00d6caf8af3b05f1d3"
    },
    @{
        Url = "https://github.com/zarf-dev/zarf/releases/download/v0.87.0/zarf_v0.87.0_Linux_amd64"
        Path = "downloads\zarf_v0.87.0_Linux_amd64"
        Sha256 = "50c344ee06bcd968e4464d50beb3c508ed784066297598a019db8a4d8eeff0cd"
    },
    @{
        Url = "https://github.com/zarf-dev/zarf/releases/download/v0.87.0/zarf_v0.87.0_Windows_amd64.exe"
        Path = "downloads\zarf_v0.87.0_Windows_amd64.exe"
        Sha256 = "4c024a98ad4a98a7703c07e9cd6b988d4eda3a1a88fc9e25c51fae7c9239cc2c"
    },
    @{
        Url = "https://github.com/zarf-dev/zarf/releases/download/v0.87.0/zarf-init-amd64-v0.87.0.tar.zst"
        Path = "downloads\zarf-init-amd64-v0.87.0.tar.zst"
        Sha256 = "02281d04558ba0775dde7213166f094e5e183d8aa61033525ed21f3d706400b1"
    }
)

foreach ($item in $downloads) {
    $fullPath = Join-Path (Get-Location) $item.Path
    $needDownload = $true
    if (Test-Path $fullPath) {
        $hash = (Get-FileHash -Algorithm SHA256 $fullPath).Hash.ToLower()
        if ($hash -eq $item.Sha256.ToLower()) {
            Write-Host "Already downloaded and verified: $($item.Path)"
            $needDownload = $false
        } else {
            Write-Host "File exists but hash mismatch, re-downloading: $($item.Path)"
            Remove-Item -Force $fullPath
        }
    }
    if ($needDownload) {
        Write-Host "Downloading $($item.Url) -> $($item.Path) ..."
        & curl.exe -sL -C - --retry 5 --retry-delay 2 -o $fullPath $item.Url
        if ($LASTEXITCODE -ne 0) {
            throw "Failed to download $($item.Url)"
        }
        $hash = (Get-FileHash -Algorithm SHA256 $fullPath).Hash.ToLower()
        if ($hash -ne $item.Sha256.ToLower()) {
            throw "Hash verification failed for $($item.Path)! Expected $($item.Sha256), got $hash"
        }
        Write-Host "Verified SHA256: $($item.Path)"
    }
}

Write-Host "All downloads completed and verified successfully!"
