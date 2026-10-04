$ErrorActionPreference = "Stop"

$workspace = "e:\code\airgap-kind"
$downloads = Join-Path $workspace "downloads"
$buildDir = Join-Path $workspace "build"
$distDir = Join-Path $workspace "dist"

Write-Host "Creating clean build directory..."
if (Test-Path $buildDir) {
    Remove-Item -Recurse -Force $buildDir
}
New-Item -ItemType Directory -Force -Path $buildDir | Out-Null
New-Item -ItemType Directory -Force -Path $distDir | Out-Null

$linuxPkgDir = Join-Path $buildDir "airgap-kind-zarf-linux-amd64"
$winPkgDir = Join-Path $buildDir "airgap-kind-zarf-windows-amd64"

# Create folder structures
foreach ($pkgDir in @($linuxPkgDir, $winPkgDir)) {
    New-Item -ItemType Directory -Force -Path (Join-Path $pkgDir "bin") | Out-Null
    New-Item -ItemType Directory -Force -Path (Join-Path $pkgDir "images") | Out-Null
    New-Item -ItemType Directory -Force -Path (Join-Path $pkgDir "zarf-packages") | Out-Null
    New-Item -ItemType Directory -Force -Path (Join-Path $pkgDir "configs") | Out-Null
    New-Item -ItemType Directory -Force -Path (Join-Path $pkgDir "scripts") | Out-Null
}

Write-Host "Copying shared assets..."
# Node image
Copy-Item (Join-Path $downloads "kindest-node-v1.37.0.tar") (Join-Path $linuxPkgDir "images\kindest-node-v1.37.0.tar")
Copy-Item (Join-Path $downloads "kindest-node-v1.37.0.tar") (Join-Path $winPkgDir "images\kindest-node-v1.37.0.tar")

# Zarf init package
Copy-Item (Join-Path $downloads "zarf-init-amd64-v0.87.0.tar.zst") (Join-Path $linuxPkgDir "zarf-packages\zarf-init-amd64-v0.87.0.tar.zst")
Copy-Item (Join-Path $downloads "zarf-init-amd64-v0.87.0.tar.zst") (Join-Path $winPkgDir "zarf-packages\zarf-init-amd64-v0.87.0.tar.zst")

Write-Host "Copying Linux binaries..."
Copy-Item (Join-Path $downloads "kind-linux-amd64") (Join-Path $linuxPkgDir "bin\kind")
Copy-Item (Join-Path $downloads "zarf_v0.87.0_Linux_amd64") (Join-Path $linuxPkgDir "bin\zarf")
Copy-Item (Join-Path $downloads "kubectl-linux-amd64") (Join-Path $linuxPkgDir "bin\kubectl")

Write-Host "Copying Windows binaries..."
Copy-Item (Join-Path $downloads "kind-windows-amd64.exe") (Join-Path $winPkgDir "bin\kind.exe")
Copy-Item (Join-Path $downloads "zarf_v0.87.0_Windows_amd64.exe") (Join-Path $winPkgDir "bin\zarf.exe")
Copy-Item (Join-Path $downloads "kubectl-windows-amd64.exe") (Join-Path $winPkgDir "bin\kubectl.exe")

Write-Host "Writing cluster configurations..."
$singleNodeYaml = @"
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
name: airgap-cluster
nodes:
- role: control-plane
  image: kindest/node:v1.37.0
  extraPortMappings:
  # Ingress HTTP
  - containerPort: 80
    hostPort: 80
    protocol: TCP
  # Ingress HTTPS
  - containerPort: 443
    hostPort: 443
    protocol: TCP
"@

$multiNodeYaml = @"
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
name: airgap-cluster-ha
nodes:
- role: control-plane
  image: kindest/node:v1.37.0
  extraPortMappings:
  - containerPort: 80
    hostPort: 80
    protocol: TCP
  - containerPort: 443
    hostPort: 443
    protocol: TCP
- role: worker
  image: kindest/node:v1.37.0
- role: worker
  image: kindest/node:v1.37.0
"@

# Write configs with Unix LF
[System.IO.File]::WriteAllText((Join-Path $linuxPkgDir "configs\kind-cluster.yaml"), ($singleNodeYaml -replace "`r`n", "`n"))
[System.IO.File]::WriteAllText((Join-Path $linuxPkgDir "configs\kind-cluster-multi-node.yaml"), ($multiNodeYaml -replace "`r`n", "`n"))

[System.IO.File]::WriteAllText((Join-Path $winPkgDir "configs\kind-cluster.yaml"), $singleNodeYaml)
[System.IO.File]::WriteAllText((Join-Path $winPkgDir "configs\kind-cluster-multi-node.yaml"), $multiNodeYaml)

Write-Host "Writing Linux scripts (LF line endings)..."

$sh01 = @'
#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
IMAGE_TAR="${ROOT_DIR}/images/kindest-node-v1.37.0.tar"

echo "=== [1/3] Loading Kind node container image ==="
if [ ! -f "${IMAGE_TAR}" ]; then
  echo "Error: Node image archive not found at ${IMAGE_TAR}" >&2
  exit 1
fi

if command -v docker >/dev/null 2>&1; then
  CONTAINER_CLI="docker"
elif command -v podman >/dev/null 2>&1; then
  CONTAINER_CLI="podman"
else
  echo "Error: Neither docker nor podman was found in PATH." >&2
  echo "Please install and start Docker or Podman before continuing." >&2
  exit 1
fi

echo "Using container runtime: ${CONTAINER_CLI}"
echo "Loading image from ${IMAGE_TAR} ..."
${CONTAINER_CLI} load -i "${IMAGE_TAR}"

# Ensure explicit tag
${CONTAINER_CLI} tag kindest/node:v1.37.0 kindest/node:v1.37.0 2>/dev/null || true

echo "✓ Kind node image successfully loaded into ${CONTAINER_CLI}:"
${CONTAINER_CLI} images | grep -E "kindest/node|REPOSITORY" || true
'@

$sh02 = @'
#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
export PATH="${ROOT_DIR}/bin:${PATH}"

CLUSTER_NAME="${1:-airgap-cluster}"
CONFIG_FILE="${2:-${ROOT_DIR}/configs/kind-cluster.yaml}"

echo "=== [2/3] Provisioning Airgap Kind Cluster ==="
echo "Cluster Name : ${CLUSTER_NAME}"
echo "Config File  : ${CONFIG_FILE}"

if ! command -v kind >/dev/null 2>&1; then
  echo "Error: kind binary not found in ${ROOT_DIR}/bin" >&2
  exit 1
fi

if kind get clusters 2>/dev/null | grep -q "^${CLUSTER_NAME}$"; then
  echo "Cluster '${CLUSTER_NAME}' already exists."
else
  echo "Creating Kind cluster '${CLUSTER_NAME}' using offline image kindest/node:v1.37.0 ..."
  kind create cluster \
    --name "${CLUSTER_NAME}" \
    --config "${CONFIG_FILE}" \
    --image "kindest/node:v1.37.0"
fi

echo "Waiting for cluster nodes to become Ready..."
kubectl wait --for=condition=Ready nodes --all --timeout=180s

echo "✓ Airgap Kind cluster is Ready!"
kubectl get nodes -o wide
'@

$sh03 = @'
#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
export PATH="${ROOT_DIR}/bin:${PATH}"

ZARF_INIT_PKG="${ROOT_DIR}/zarf-packages/zarf-init-amd64-v0.87.0.tar.zst"

echo "=== [3/3] Initializing Zarf in Airgap Cluster ==="

if ! command -v zarf >/dev/null 2>&1; then
  echo "Error: zarf binary not found in ${ROOT_DIR}/bin" >&2
  exit 1
fi

if [ ! -f "${ZARF_INIT_PKG}" ]; then
  echo "Error: Zarf init package not found at ${ZARF_INIT_PKG}" >&2
  exit 1
fi

echo "Deploying Zarf init package into the active Kubernetes cluster..."
zarf init "${ZARF_INIT_PKG}" --confirm "$@"

echo "✓ Zarf successfully initialized!"
zarf package list
'@

$shQuickstart = @'
#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
export PATH="${ROOT_DIR}/bin:${PATH}"

CLUSTER_NAME="${1:-airgap-cluster}"
CONFIG_FILE="${2:-${ROOT_DIR}/configs/kind-cluster.yaml}"

echo "=========================================================="
echo "    Airgap Kind & Zarf Standalone Quickstart Bootstrap   "
echo "=========================================================="

"${ROOT_DIR}/scripts/01-load-images.sh"
"${ROOT_DIR}/scripts/02-create-cluster.sh" "${CLUSTER_NAME}" "${CONFIG_FILE}"
"${ROOT_DIR}/scripts/03-init-zarf.sh"

echo ""
echo "=========================================================="
echo "  ✓ Bootstrap Complete! Cluster and Zarf Ready for Use    "
echo "=========================================================="
echo "Tools available in: ${ROOT_DIR}/bin"
echo ""
echo "To add binaries to your current shell PATH:"
echo "  export PATH=\"${ROOT_DIR}/bin:\$PATH\""
echo ""
echo "To interact with your cluster:"
echo "  kubectl get nodes"
echo "  kubectl get pods -A"
echo "  zarf package list"
echo ""
echo "To retrieve internal Zarf credentials (registry, etc.):"
echo "  zarf tools get-creds"
echo ""
echo "To tear down the cluster:"
echo "  ${ROOT_DIR}/scripts/teardown.sh ${CLUSTER_NAME}"
echo "=========================================================="
'@

$shTeardown = @'
#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
export PATH="${ROOT_DIR}/bin:${PATH}"

CLUSTER_NAME="${1:-airgap-cluster}"

echo "Deleting Kind cluster '${CLUSTER_NAME}'..."
kind delete cluster --name "${CLUSTER_NAME}"
echo "✓ Kind cluster '${CLUSTER_NAME}' deleted."
'@

$shRootQuickstart = @'
#!/usr/bin/env bash
exec "$(dirname "$0")/scripts/quickstart.sh" "$@"
'@

$shRootTeardown = @'
#!/usr/bin/env bash
exec "$(dirname "$0")/scripts/teardown.sh" "$@"
'@

function Write-UnixFile($path, $content) {
    [System.IO.File]::WriteAllText($path, ($content -replace "`r`n", "`n"))
}

# Write Linux scripts
Write-UnixFile (Join-Path $linuxPkgDir "scripts\01-load-images.sh") $sh01
Write-UnixFile (Join-Path $linuxPkgDir "scripts\02-create-cluster.sh") $sh02
Write-UnixFile (Join-Path $linuxPkgDir "scripts\03-init-zarf.sh") $sh03
Write-UnixFile (Join-Path $linuxPkgDir "scripts\quickstart.sh") $shQuickstart
Write-UnixFile (Join-Path $linuxPkgDir "scripts\teardown.sh") $shTeardown
Write-UnixFile (Join-Path $linuxPkgDir "quickstart.sh") $shRootQuickstart
Write-UnixFile (Join-Path $linuxPkgDir "teardown.sh") $shRootTeardown

# Also copy shell scripts to Windows pkg for Git Bash / WSL / MSYS2 users
Write-UnixFile (Join-Path $winPkgDir "scripts\01-load-images.sh") $sh01
Write-UnixFile (Join-Path $winPkgDir "scripts\02-create-cluster.sh") $sh02
Write-UnixFile (Join-Path $winPkgDir "scripts\03-init-zarf.sh") $sh03
Write-UnixFile (Join-Path $winPkgDir "scripts\quickstart.sh") $shQuickstart
Write-UnixFile (Join-Path $winPkgDir "scripts\teardown.sh") $shTeardown
Write-UnixFile (Join-Path $winPkgDir "quickstart.sh") $shRootQuickstart
Write-UnixFile (Join-Path $winPkgDir "teardown.sh") $shRootTeardown

Write-Host "Writing Windows PowerShell and Batch scripts..."

$ps01 = @'
[CmdletBinding()]
param()

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RootDir = Split-Path -Parent $ScriptDir
$ImageTar = Join-Path $RootDir "images\kindest-node-v1.37.0.tar"

Write-Host "=== [1/3] Loading Kind node container image ===" -ForegroundColor Cyan
if (-not (Test-Path $ImageTar)) {
    Write-Error "Kind node image not found at $ImageTar"
    exit 1
}

$ContainerCli = $null
if (Get-Command docker -ErrorAction SilentlyContinue) {
    $ContainerCli = "docker"
} elseif (Get-Command podman -ErrorAction SilentlyContinue) {
    $ContainerCli = "podman"
} else {
    Write-Error "Neither Docker nor Podman was found in PATH. Please start Docker Desktop or Podman."
    exit 1
}

Write-Host "Using container runtime: $ContainerCli"
Write-Host "Loading image: $ImageTar ..."
& $ContainerCli load -i $ImageTar
if ($LASTEXITCODE -ne 0) {
    Write-Error "Failed to load image into $ContainerCli"
    exit $LASTEXITCODE
}

& $ContainerCli tag kindest/node:v1.37.0 kindest/node:v1.37.0 2>$null
Write-Host "`u{2713} Kind node image successfully loaded into $ContainerCli" -ForegroundColor Green
'@

$ps02 = @'
[CmdletBinding()]
param(
    [string]$ClusterName = "airgap-cluster",
    [string]$ConfigFile = ""
)

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RootDir = Split-Path -Parent $ScriptDir
$BinDir = Join-Path $RootDir "bin"
$env:PATH = "$BinDir;$env:PATH"

if ([string]::IsNullOrEmpty($ConfigFile)) {
    $ConfigFile = Join-Path $RootDir "configs\kind-cluster.yaml"
}

Write-Host "=== [2/3] Provisioning Airgap Kind Cluster ===" -ForegroundColor Cyan
Write-Host "Cluster Name : $ClusterName"
Write-Host "Config File  : $ConfigFile"

$existing = & (Join-Path $BinDir "kind.exe") get clusters 2>$null
if ($existing -contains $ClusterName) {
    Write-Host "Cluster '$ClusterName' already exists." -ForegroundColor Yellow
} else {
    Write-Host "Creating Kind cluster '$ClusterName' using offline image kindest/node:v1.37.0 ..."
    & (Join-Path $BinDir "kind.exe") create cluster --name $ClusterName --config $ConfigFile --image kindest/node:v1.37.0
    if ($LASTEXITCODE -ne 0) {
        Write-Error "Failed to create Kind cluster"
        exit $LASTEXITCODE
    }
}

Write-Host "Waiting for cluster nodes to become Ready..."
& (Join-Path $BinDir "kubectl.exe") wait --for=condition=Ready nodes --all --timeout=180s
if ($LASTEXITCODE -ne 0) {
    Write-Warning "Timed out waiting for nodes to report Ready. Checking node status..."
}

Write-Host "`u{2713} Airgap Kind cluster is Ready!" -ForegroundColor Green
& (Join-Path $BinDir "kubectl.exe") get nodes -o wide
'@

$ps03 = @'
[CmdletBinding()]
param(
    [Parameter(ValueFromRemainingArguments=$true)]
    [string[]]$ExtraArgs
)

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RootDir = Split-Path -Parent $ScriptDir
$BinDir = Join-Path $RootDir "bin"
$env:PATH = "$BinDir;$env:PATH"

$InitPkg = Join-Path $RootDir "zarf-packages\zarf-init-amd64-v0.87.0.tar.zst"

Write-Host "=== [3/3] Initializing Zarf in Airgap Cluster ===" -ForegroundColor Cyan
if (-not (Test-Path $InitPkg)) {
    Write-Error "Zarf init package not found at $InitPkg"
    exit 1
}

Write-Host "Deploying Zarf init package into active Kubernetes cluster..."
& (Join-Path $BinDir "zarf.exe") init $InitPkg --confirm $ExtraArgs
if ($LASTEXITCODE -ne 0) {
    Write-Error "Zarf initialization failed"
    exit $LASTEXITCODE
}

Write-Host "`u{2713} Zarf successfully initialized!" -ForegroundColor Green
& (Join-Path $BinDir "zarf.exe") package list
'@

$psQuickstart = @'
[CmdletBinding()]
param(
    [string]$ClusterName = "airgap-cluster",
    [string]$ConfigFile = ""
)

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RootDir = Split-Path -Parent $ScriptDir
$BinDir = Join-Path $RootDir "bin"
$env:PATH = "$BinDir;$env:PATH"

Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host "    Airgap Kind & Zarf Standalone Quickstart Bootstrap   " -ForegroundColor Cyan
Write-Host "==========================================================" -ForegroundColor Cyan

& (Join-Path $ScriptDir "01-load-images.ps1")
& (Join-Path $ScriptDir "02-create-cluster.ps1") -ClusterName $ClusterName -ConfigFile $ConfigFile
& (Join-Path $ScriptDir "03-init-zarf.ps1")

Write-Host ""
Write-Host "==========================================================" -ForegroundColor Green
Write-Host "  `u{2713} Bootstrap Complete! Cluster and Zarf Ready for Use    " -ForegroundColor Green
Write-Host "==========================================================" -ForegroundColor Green
Write-Host "Tools available in: $BinDir"
Write-Host ""
Write-Host "To add tools to your current PowerShell session:"
Write-Host "  `$env:PATH = `"$BinDir;`$env:PATH`""
Write-Host ""
Write-Host "To interact with your cluster:"
Write-Host "  kubectl get nodes"
Write-Host "  kubectl get pods -A"
Write-Host "  zarf package list"
Write-Host ""
Write-Host "To retrieve internal Zarf credentials (registry, etc.):"
Write-Host "  zarf tools get-creds"
Write-Host ""
Write-Host "To tear down the cluster:"
Write-Host "  .\scripts\teardown.ps1 -ClusterName $ClusterName"
Write-Host "==========================================================" -ForegroundColor Green
'@

$psTeardown = @'
[CmdletBinding()]
param(
    [string]$ClusterName = "airgap-cluster"
)

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RootDir = Split-Path -Parent $ScriptDir
$BinDir = Join-Path $RootDir "bin"
$env:PATH = "$BinDir;$env:PATH"

Write-Host "Deleting Kind cluster '$ClusterName'..." -ForegroundColor Yellow
& (Join-Path $BinDir "kind.exe") delete cluster --name $ClusterName
Write-Host "`u{2713} Kind cluster '$ClusterName' deleted." -ForegroundColor Green
'@

$psRootQuickstart = @'
param(
    [string]$ClusterName = "airgap-cluster",
    [string]$ConfigFile = ""
)
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
& (Join-Path $ScriptDir "scripts\quickstart.ps1") -ClusterName $ClusterName -ConfigFile $ConfigFile
'@

$batRootQuickstart = @'
@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\quickstart.ps1" %*
'@

$psRootTeardown = @'
param(
    [string]$ClusterName = "airgap-cluster"
)
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
& (Join-Path $ScriptDir "scripts\teardown.ps1") -ClusterName $ClusterName
'@

$batRootTeardown = @'
@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\teardown.ps1" %*
'@

# Write Windows scripts
Set-Content -Path (Join-Path $winPkgDir "scripts\01-load-images.ps1") -Value $ps01
Set-Content -Path (Join-Path $winPkgDir "scripts\02-create-cluster.ps1") -Value $ps02
Set-Content -Path (Join-Path $winPkgDir "scripts\03-init-zarf.ps1") -Value $ps03
Set-Content -Path (Join-Path $winPkgDir "scripts\quickstart.ps1") -Value $psQuickstart
Set-Content -Path (Join-Path $winPkgDir "scripts\teardown.ps1") -Value $psTeardown
Set-Content -Path (Join-Path $winPkgDir "quickstart.ps1") -Value $psRootQuickstart
Set-Content -Path (Join-Path $winPkgDir "quickstart.bat") -Value $batRootQuickstart
Set-Content -Path (Join-Path $winPkgDir "teardown.ps1") -Value $psRootTeardown
Set-Content -Path (Join-Path $winPkgDir "teardown.bat") -Value $batRootTeardown

Write-Host "Writing README files..."

$readmeLinux = @'
# Airgap Kind & Zarf Offline Distribution (Linux amd64)

This package contains everything required to bootstrap a Kubernetes cluster with **Kind** and initialize **Zarf** in an isolated, air-gapped environment without any internet access.

## Included Components & Versions

| Component | Version | Architecture | Description |
|---|---|---|---|
| **Kind CLI** | `v0.33.0` | `linux/amd64` | Kubernetes in Docker node manager CLI |
| **Kubernetes Node Image** | `v1.37.0` | `linux/amd64` | `kindest/node:v1.37.0` preloaded image tarball |
| **Kubectl CLI** | `v1.37.1` | `linux/amd64` | Official Kubernetes control CLI |
| **Zarf CLI** | `v0.87.0` | `linux/amd64` | Airgap Kubernetes packaging & delivery tool |
| **Zarf Init Package** | `v0.87.0` | `amd64` | Complete offline bundle with Zarf registry, agent, injector |

## Directory Layout

```
.
├── bin/
│   ├── kind                     # Kind binary
│   ├── zarf                     # Zarf binary
│   └── kubectl                  # Kubectl binary
├── images/
│   └── kindest-node-v1.37.0.tar # Exported node container image (Kubernetes v1.37.0)
├── zarf-packages/
│   └── zarf-init-amd64-v0.87.0.tar.zst # Zarf init package
├── configs/
│   ├── kind-cluster.yaml        # Single-node cluster config (ports 80 & 443 forwarded)
│   └── kind-cluster-multi-node.yaml # 3-node HA cluster config (1 CP + 2 Workers)
├── scripts/
│   ├── 01-load-images.sh        # Loads node image into Docker or Podman
│   ├── 02-create-cluster.sh     # Provisions the Kind cluster
│   ├── 03-init-zarf.sh          # Initializes Zarf into the cluster
│   ├── quickstart.sh            # Runs 01, 02, and 03 in one go
│   └── teardown.sh              # Deletes the cluster
├── quickstart.sh                # Root convenience quickstart script
├── teardown.sh                  # Root convenience teardown script
└── sha256sums.txt               # Verification checksums for all files
```

## Prerequisites

On the target airgap host:
1. Linux x86_64 (`linux/amd64`).
2. **Docker** (`docker >= 20.10`) or **Podman** (`podman >= 4.0`) installed and running with rootless or root socket accessible.

## Quickstart (One-Step Bootstrap)

Extract the archive and run:

```bash
tar -xzf airgap-kind-zarf-linux-amd64.tar.gz
cd airgap-kind-zarf-linux-amd64

# Run all 3 bootstrap stages automatically:
./quickstart.sh
```

## Step-by-Step Execution

If you prefer to run each step manually:

### 1. Add Binaries to PATH
```bash
export PATH="$(pwd)/bin:$PATH"
```

### 2. Load the Node Image into Docker / Podman
```bash
./scripts/01-load-images.sh
# Or directly:
# docker load -i images/kindest-node-v1.37.0.tar
```

### 3. Create the Cluster
```bash
./scripts/02-create-cluster.sh
# Or create with multi-node config:
# ./scripts/02-create-cluster.sh airgap-ha configs/kind-cluster-multi-node.yaml
```

Verify the cluster status:
```bash
kubectl get nodes -o wide
kubectl get pods -A
```

### 4. Initialize Zarf
```bash
./scripts/03-init-zarf.sh
# Or directly:
# zarf init zarf-packages/zarf-init-amd64-v0.87.0.tar.zst --confirm
```

Verify Zarf initialization:
```bash
zarf package list
kubectl get pods -n zarf
```

## Interacting with Zarf & Kubernetes

- **Inspect Zarf Service Credentials**:
  ```bash
  zarf tools get-creds
  ```
- **Access Zarf Registry**:
  ```bash
  zarf connect registry
  ```
- **Deploy Offline Zarf Packages**:
  ```bash
  zarf package deploy ./my-package-amd64.tar.zst --confirm
  ```

## Teardown / Cleanup

To delete the cluster when finished:
```bash
./teardown.sh
```
'@

$readmeWin = @'
# Airgap Kind & Zarf Offline Distribution (Windows amd64)

This package contains everything required to bootstrap a Kubernetes cluster with **Kind** and initialize **Zarf** in an isolated, air-gapped Windows environment without any internet access.

## Included Components & Versions

| Component | Version | Architecture | Description |
|---|---|---|---|
| **Kind CLI** | `v0.33.0` | `windows/amd64` | Kubernetes in Docker node manager CLI (`kind.exe`) |
| **Kubernetes Node Image** | `v1.37.0` | `linux/amd64` | `kindest/node:v1.37.0` preloaded image tarball |
| **Kubectl CLI** | `v1.37.1` | `windows/amd64` | Official Kubernetes control CLI (`kubectl.exe`) |
| **Zarf CLI** | `v0.87.0` | `windows/amd64` | Airgap Kubernetes packaging & delivery tool (`zarf.exe`) |
| **Zarf Init Package** | `v0.87.0` | `amd64` | Complete offline bundle with Zarf registry, agent, injector |

## Directory Layout

```
.
├── bin/
│   ├── kind.exe                 # Kind binary
│   ├── zarf.exe                 # Zarf binary
│   └── kubectl.exe              # Kubectl binary
├── images/
│   └── kindest-node-v1.37.0.tar # Exported node container image (Kubernetes v1.37.0)
├── zarf-packages/
│   └── zarf-init-amd64-v0.87.0.tar.zst # Zarf init package
├── configs/
│   ├── kind-cluster.yaml        # Single-node cluster config (ports 80 & 443 forwarded)
│   └── kind-cluster-multi-node.yaml # 3-node HA cluster config (1 CP + 2 Workers)
├── scripts/
│   ├── 01-load-images.ps1 / .sh # Loads node image into Docker or Podman
│   ├── 02-create-cluster.ps1 / .sh # Provisions the Kind cluster
│   ├── 03-init-zarf.ps1 / .sh   # Initializes Zarf into the cluster
│   ├── quickstart.ps1 / .sh     # Runs 01, 02, and 03 in one go
│   └── teardown.ps1 / .sh       # Deletes the cluster
├── quickstart.bat               # CMD wrapper for quickstart
├── quickstart.ps1               # PowerShell wrapper for quickstart
├── teardown.bat                 # CMD wrapper for teardown
├── teardown.ps1                 # PowerShell wrapper for teardown
└── sha256sums.txt               # Verification checksums for all files
```

## Prerequisites

On the target airgap host:
1. Windows 10/11 or Windows Server 2022/2025 (x86_64).
2. **Docker Desktop** (with WSL2 or Hyper-V backend) or **Podman Desktop** running.
3. PowerShell 5.1+ or PowerShell 7+.

## Quickstart (One-Step Bootstrap)

Extract the archive and run from PowerShell:

```powershell
tar -xzf airgap-kind-zarf-windows-amd64.tar.gz
cd airgap-kind-zarf-windows-amd64

# Run all 3 bootstrap stages automatically:
.\quickstart.ps1
```

Or from Command Prompt (`cmd.exe`):
```cmd
quickstart.bat
```

## Step-by-Step Execution

### 1. Add Binaries to PATH (in current PowerShell session)
```powershell
$env:PATH = "$((Get-Location).Path)\bin;$env:PATH"
```

### 2. Load the Node Image into Docker / Podman
```powershell
.\scripts\01-load-images.ps1
# Or directly:
# docker load -i images\kindest-node-v1.37.0.tar
```

### 3. Create the Cluster
```powershell
.\scripts\02-create-cluster.ps1
# Or create multi-node cluster:
# .\scripts\02-create-cluster.ps1 -ClusterName airgap-ha -ConfigFile configs\kind-cluster-multi-node.yaml
```

Verify cluster status:
```powershell
kubectl get nodes -o wide
kubectl get pods -A
```

### 4. Initialize Zarf
```powershell
.\scripts\03-init-zarf.ps1
# Or directly:
# zarf init zarf-packages\zarf-init-amd64-v0.87.0.tar.zst --confirm
```

Verify Zarf initialization:
```powershell
zarf package list
kubectl get pods -n zarf
```

## Interacting with Zarf & Kubernetes

- **Inspect Zarf Service Credentials**:
  ```powershell
  zarf tools get-creds
  ```
- **Access Zarf Registry**:
  ```powershell
  zarf connect registry
  ```
- **Deploy Offline Zarf Packages**:
  ```powershell
  zarf package deploy .\my-package-amd64.tar.zst --confirm
  ```

## Teardown / Cleanup

To delete the cluster when finished:
```powershell
.\teardown.ps1
```
'@

Write-UnixFile (Join-Path $linuxPkgDir "README.md") $readmeLinux
Set-Content -Path (Join-Path $winPkgDir "README.md") -Value $readmeWin

Write-Host "Generating SHA256 checksum manifests for packages..."

function Generate-Checksums($targetDir) {
    $manifestFile = Join-Path $targetDir "sha256sums.txt"
    if (Test-Path $manifestFile) { Remove-Item -Force $manifestFile }
    
    $files = Get-ChildItem -Path $targetDir -Recurse -File | Where-Object { $_.Name -ne "sha256sums.txt" }
    $lines = @()
    foreach ($file in $files) {
        $hash = (Get-FileHash -Algorithm SHA256 $file.FullName).Hash.ToLower()
        $relPath = $file.FullName.Substring($targetDir.Length + 1).Replace("\", "/")
        $lines += "$hash  $relPath"
    }
    $lines = $lines | Sort-Object
    [System.IO.File]::WriteAllText($manifestFile, (($lines -join "`n") + "`n"))
}

Generate-Checksums $linuxPkgDir
Generate-Checksums $winPkgDir

Write-Host "Directory preparation complete!"
