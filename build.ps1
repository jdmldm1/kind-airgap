$ErrorActionPreference = "Continue"
$PSDefaultParameterValues["*:ErrorAction"] = "Stop"

$Root = $PSScriptRoot
$Src = Join-Path $Root "bundle"
$Downloads = Join-Path $Root "downloads"
$Build = Join-Path $Root "build"
$Dist = Join-Path $Root "dist"
$Tar = Join-Path $env:SystemRoot "System32\tar.exe"

$NodeImage = "kindest/node:v1.37.0"
$NodeImageDigest = "sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5"
$NodeTar = Join-Path $Downloads "kindest-node-v1.37.0.tar"
$ZarfInit = "zarf-init-amd64-v0.87.0.tar.zst"

function Assert-ExitCode([string]$What) {
    if ($LASTEXITCODE -ne 0) { throw "$What failed (exit code $LASTEXITCODE)" }
}

function Get-Sha256([string]$Path) {
    (Get-FileHash -Algorithm SHA256 $Path).Hash.ToLower()
}

function Write-Lf([string]$Path, [string[]]$Lines) {
    [System.IO.File]::WriteAllText($Path, (($Lines -join "`n") + "`n"), (New-Object System.Text.UTF8Encoding $false))
}

Write-Host "== Downloading dependencies"
New-Item -ItemType Directory -Force -Path $Downloads | Out-Null
foreach ($line in Get-Content (Join-Path $Root "deps.txt")) {
    if (-not $line.Trim() -or $line.StartsWith("#")) { continue }
    $file, $sha, $url = -split $line
    $dest = Join-Path $Downloads $file
    if ((Test-Path $dest) -and (Get-Sha256 $dest) -eq $sha) { continue }
    Write-Host $file
    & curl.exe -fsSL --retry 5 --retry-delay 2 -o $dest $url
    Assert-ExitCode "Downloading $url"
    if ((Get-Sha256 $dest) -ne $sha) { throw "Checksum mismatch: $file" }
}

if (-not (Test-Path $NodeTar)) {
    Write-Host "== Exporting $NodeImage"
    & docker pull --platform linux/amd64 "$NodeImage@$NodeImageDigest"
    Assert-ExitCode "docker pull"
    & docker tag "$NodeImage@$NodeImageDigest" $NodeImage
    Assert-ExitCode "docker tag"
    & docker save -o $NodeTar $NodeImage
    Assert-ExitCode "docker save"
}

Write-Host "== Assembling bundles"
foreach ($dir in $Build, $Dist) {
    if (Test-Path $dir) { Remove-Item -Recurse -Force $dir }
}
New-Item -ItemType Directory -Force -Path $Dist | Out-Null

function Export-Bundle([string]$Os, [string]$Ext) {
    $name = "airgap-kind-zarf-$Os-amd64"
    $dir = Join-Path $Build $name
    foreach ($sub in "bin", "images", "zarf-packages") {
        New-Item -ItemType Directory -Force -Path (Join-Path $dir $sub) | Out-Null
    }
    Copy-Item -Recurse (Join-Path $Src "configs"), (Join-Path $Src "scripts") $dir
    Copy-Item (Join-Path $Src "*.sh") $dir
    Copy-Item $NodeTar (Join-Path $dir "images")
    Copy-Item (Join-Path $Downloads $ZarfInit) (Join-Path $dir "zarf-packages")
    foreach ($tool in "kind", "kubectl", "zarf") {
        Copy-Item (Join-Path $Downloads "$tool-$Os-amd64$Ext") (Join-Path $dir "bin\$tool$Ext")
    }
    Copy-Item (Join-Path $Root "docs\README-$Os.md") (Join-Path $dir "README.md")
    if ($Os -eq "windows") {
        Copy-Item (Join-Path $Src "*.ps1"), (Join-Path $Src "*.bat") $dir
    } else {
        Remove-Item (Join-Path $dir "scripts\*.ps1")
    }

    $files = Get-ChildItem -Path $dir -Recurse -File | ForEach-Object {
        $rel = $_.FullName.Substring($dir.Length + 1).Replace("\", "/")
        [PSCustomObject]@{ Rel = $rel; Full = $_.FullName }
    } | Sort-Object Rel
    Write-Lf (Join-Path $dir "sha256sums.txt") ($files | ForEach-Object { "$(Get-Sha256 $_.Full)  $($_.Rel)" })

    # bsdtar reads an mtree spec so Linux binaries and shell scripts keep their executable bit.
    $spec = @("#mtree", "./$name type=dir mode=0755 uname=root gname=root")
    foreach ($d in Get-ChildItem -Path $dir -Recurse -Directory | Sort-Object FullName) {
        $spec += "./$name/$($d.FullName.Substring($dir.Length + 1).Replace("\", "/")) type=dir mode=0755 uname=root gname=root"
    }
    foreach ($f in @($files.Rel) + "sha256sums.txt") {
        $mode = if ($f -like "bin/*" -or $f -like "*.sh") { "0755" } else { "0644" }
        $spec += "./$name/$f type=file mode=$mode uname=root gname=root contents=$name/$f"
    }
    $specPath = Join-Path $Build "$name.mtree"
    Write-Lf $specPath $spec
    Push-Location $Build
    try {
        & $Tar -czf (Join-Path $Dist "$name.tar.gz") "@$name.mtree"
        Assert-ExitCode "Creating $name.tar.gz"
    } finally {
        Pop-Location
    }
    Remove-Item $specPath
}
Export-Bundle "linux" ""
Export-Bundle "windows" ".exe"

Write-Host "== Building Zarf package"
$stage = Join-Path $Build "zarf-package"
New-Item -ItemType Directory -Force -Path (Join-Path $stage "bin"), (Join-Path $stage "images") | Out-Null
Copy-Item -Recurse (Join-Path $Src "zarf.yaml"), (Join-Path $Src "configs"), (Join-Path $Src "scripts") $stage
Copy-Item $NodeTar (Join-Path $stage "images")
foreach ($tool in "kind", "kubectl") {
    Copy-Item (Join-Path $Downloads "$tool-linux-amd64") (Join-Path $stage "bin\$tool")
    Copy-Item (Join-Path $Downloads "$tool-windows-amd64.exe") (Join-Path $stage "bin\$tool.exe")
}
& (Join-Path $Downloads "zarf-windows-amd64.exe") package create $stage --confirm --output $Dist
Assert-ExitCode "zarf package create"

$sums = Get-ChildItem -Path $Dist -File | Where-Object { $_.Name -ne "SHA256SUMS.txt" } | Sort-Object Name |
    ForEach-Object { "$(Get-Sha256 $_.FullName)  $($_.Name)" }
Write-Lf (Join-Path $Dist "SHA256SUMS.txt") $sums
Write-Host "== Done"
$sums
