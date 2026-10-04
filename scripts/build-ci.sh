#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

DOWNLOADS_DIR="${ROOT_DIR}/downloads"
BUILD_DIR="${ROOT_DIR}/build"
DIST_DIR="${ROOT_DIR}/dist"
PKG_DIR="${ROOT_DIR}/packages/airgap-kind"

mkdir -p "${DOWNLOADS_DIR}" "${BUILD_DIR}" "${DIST_DIR}"

echo "=== [1/5] Downloading & Verifying Dependencies ==="

download_file() {
  local url="$1"
  local dest="$2"
  local expected_sha="$3"

  if [ -f "${dest}" ]; then
    local current_sha
    current_sha="$(sha256sum "${dest}" | awk '{print $1}')"
    if [ "${current_sha}" = "${expected_sha}" ]; then
      echo "Already downloaded & verified: $(basename "${dest}")"
      return 0
    else
      echo "Checksum mismatch for $(basename "${dest}"), re-downloading..."
      rm -f "${dest}"
    fi
  fi

  echo "Downloading ${url} -> ${dest} ..."
  curl -sL --retry 5 --retry-delay 2 -o "${dest}" "${url}"
  local actual_sha
  actual_sha="$(sha256sum "${dest}" | awk '{print $1}')"
  if [ "${actual_sha}" != "${expected_sha}" ]; then
    echo "Error: Checksum failed for ${dest}!" >&2
    echo "Expected: ${expected_sha}" >&2
    echo "Actual  : ${actual_sha}" >&2
    exit 1
  fi
  echo "✓ Verified: $(basename "${dest}")"
}

# 1. Kind CLI
download_file \
  "https://github.com/kubernetes-sigs/kind/releases/download/v0.33.0/kind-linux-amd64" \
  "${DOWNLOADS_DIR}/kind-linux-amd64" \
  "aee6151561422756b764a4ae28e7f44cda5af5a9eead3cc9985112b1de8d8e0d"

download_file \
  "https://github.com/kubernetes-sigs/kind/releases/download/v0.33.0/kind-windows-amd64" \
  "${DOWNLOADS_DIR}/kind-windows-amd64.exe" \
  "4b22adaa135368c5a465d56bbd8e520cbea87272a06ca00b6078e7b81515c9fc"

# 2. Kubectl CLI
download_file \
  "https://dl.k8s.io/release/v1.37.1/bin/linux/amd64/kubectl" \
  "${DOWNLOADS_DIR}/kubectl-linux-amd64" \
  "65691ff77eb6fa44c908b77a1082c9f092c3b9733b5cefabec0d1104890e21a8"

download_file \
  "https://dl.k8s.io/release/v1.37.1/bin/windows/amd64/kubectl.exe" \
  "${DOWNLOADS_DIR}/kubectl-windows-amd64.exe" \
  "14b93c4916a6f37a06fbc1f46b0a1d2404c4f9741be09f00d6caf8af3b05f1d3"

# 3. Zarf CLI
download_file \
  "https://github.com/zarf-dev/zarf/releases/download/v0.87.0/zarf_v0.87.0_Linux_amd64" \
  "${DOWNLOADS_DIR}/zarf_v0.87.0_Linux_amd64" \
  "50c344ee06bcd968e4464d50beb3c508ed784066297598a019db8a4d8eeff0cd"

download_file \
  "https://github.com/zarf-dev/zarf/releases/download/v0.87.0/zarf_v0.87.0_Windows_amd64.exe" \
  "${DOWNLOADS_DIR}/zarf_v0.87.0_Windows_amd64.exe" \
  "4c024a98ad4a98a7703c07e9cd6b988d4eda3a1a88fc9e25c51fae7c9239cc2c"

# 4. Zarf Init Package
download_file \
  "https://github.com/zarf-dev/zarf/releases/download/v0.87.0/zarf-init-amd64-v0.87.0.tar.zst" \
  "${DOWNLOADS_DIR}/zarf-init-amd64-v0.87.0.tar.zst" \
  "02281d04558ba0775dde7213166f094e5e183d8aa61033525ed21f3d706400b1"

# Make Linux binaries executable
chmod +x "${DOWNLOADS_DIR}/kind-linux-amd64" "${DOWNLOADS_DIR}/kubectl-linux-amd64" "${DOWNLOADS_DIR}/zarf_v0.87.0_Linux_amd64"

echo ""
echo "=== [2/5] Exporting Kind Node Container Image ==="
NODE_TAR="${DOWNLOADS_DIR}/kindest-node-v1.37.0.tar"
if [ ! -f "${NODE_TAR}" ]; then
  echo "Pulling kindest/node:v1.37.0 ..."
  docker pull --platform linux/amd64 "kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5"
  docker tag "kindest/node@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5" "kindest/node:v1.37.0"
  echo "Saving image to ${NODE_TAR} ..."
  docker save -o "${NODE_TAR}" "kindest/node:v1.37.0"
else
  echo "Using existing node image tarball: ${NODE_TAR}"
fi

echo ""
echo "=== [3/5] Assembling Distribution Packages ==="
rm -rf "${BUILD_DIR}"
mkdir -p "${BUILD_DIR}/airgap-kind-zarf-linux-amd64" "${BUILD_DIR}/airgap-kind-zarf-windows-amd64"

LINUX_BUILD="${BUILD_DIR}/airgap-kind-zarf-linux-amd64"
WIN_BUILD="${BUILD_DIR}/airgap-kind-zarf-windows-amd64"

for b in "${LINUX_BUILD}" "${WIN_BUILD}"; do
  mkdir -p "${b}/bin" "${b}/images" "${b}/zarf-packages" "${b}/configs" "${b}/scripts"
  cp "${NODE_TAR}" "${b}/images/kindest-node-v1.37.0.tar"
  cp "${DOWNLOADS_DIR}/zarf-init-amd64-v0.87.0.tar.zst" "${b}/zarf-packages/zarf-init-amd64-v0.87.0.tar.zst"
  cp -r "${PKG_DIR}/configs/"* "${b}/configs/"
  cp -r "${PKG_DIR}/scripts/"* "${b}/scripts/"
done

# Linux-specific binaries and wrappers
cp "${DOWNLOADS_DIR}/kind-linux-amd64" "${LINUX_BUILD}/bin/kind"
cp "${DOWNLOADS_DIR}/kubectl-linux-amd64" "${LINUX_BUILD}/bin/kubectl"
cp "${DOWNLOADS_DIR}/zarf_v0.87.0_Linux_amd64" "${LINUX_BUILD}/bin/zarf"

cat <<'EOF' > "${LINUX_BUILD}/quickstart.sh"
#!/usr/bin/env bash
exec "$(dirname "$0")/scripts/quickstart.sh" "$@"
EOF

cat <<'EOF' > "${LINUX_BUILD}/teardown.sh"
#!/usr/bin/env bash
exec "$(dirname "$0")/scripts/teardown.sh" "$@"
EOF

cat <<'EOF' > "${LINUX_BUILD}/multi-cluster.sh"
#!/usr/bin/env bash
ACTION="${1:-up}"
if [[ "$#" -gt 0 ]]; then shift; fi
case "$ACTION" in
  up)   exec "$(dirname "$0")/scripts/multi-cluster-up.sh" "$@" ;;
  down) exec "$(dirname "$0")/scripts/multi-cluster-down.sh" "$@" ;;
  test) exec "$(dirname "$0")/scripts/multi-cluster-test.sh" "$@" ;;
  *) echo "Usage: $0 {up|down|test} [options]"; exit 1 ;;
esac
EOF

if [ -f "${ROOT_DIR}/docs/README-linux.md" ]; then
  cp "${ROOT_DIR}/docs/README-linux.md" "${LINUX_BUILD}/README.md"
else
  cp "${PKG_DIR}/README.md" "${LINUX_BUILD}/README.md"
fi

# Windows-specific binaries and wrappers
cp "${DOWNLOADS_DIR}/kind-windows-amd64.exe" "${WIN_BUILD}/bin/kind.exe"
cp "${DOWNLOADS_DIR}/kubectl-windows-amd64.exe" "${WIN_BUILD}/bin/kubectl.exe"
cp "${DOWNLOADS_DIR}/zarf_v0.87.0_Windows_amd64.exe" "${WIN_BUILD}/bin/zarf.exe"

cat <<'EOF' > "${WIN_BUILD}/quickstart.ps1"
param([string]$ClusterName="airgap-cluster",[string]$ConfigFile="")
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
& (Join-Path $ScriptDir "scripts\quickstart.ps1") -ClusterName $ClusterName -ConfigFile $ConfigFile
EOF

cat <<'EOF' > "${WIN_BUILD}/quickstart.bat"
@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\quickstart.ps1" %*
EOF

cat <<'EOF' > "${WIN_BUILD}/teardown.ps1"
param([string]$ClusterName="airgap-cluster")
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
& (Join-Path $ScriptDir "scripts\teardown.ps1") -ClusterName $ClusterName
EOF

cat <<'EOF' > "${WIN_BUILD}/teardown.bat"
@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\teardown.ps1" %*
EOF

cat <<'EOF' > "${WIN_BUILD}/multi-cluster.ps1"
[CmdletBinding()]
param([ValidateSet("up","down","test")][string]$Action="up",[Parameter(ValueFromRemainingArguments=$true)][string[]]$RemainingArgs)
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
switch ($Action) {
  "up"   { & (Join-Path $ScriptDir "scripts\multi-cluster-up.ps1") @RemainingArgs }
  "down" { & (Join-Path $ScriptDir "scripts\multi-cluster-down.ps1") @RemainingArgs }
  "test" { & (Join-Path $ScriptDir "scripts\multi-cluster-test.ps1") @RemainingArgs }
}
EOF

cat <<'EOF' > "${WIN_BUILD}/multi-cluster.bat"
@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0multi-cluster.ps1" %*
EOF

cp "${LINUX_BUILD}/quickstart.sh" "${WIN_BUILD}/quickstart.sh"
cp "${LINUX_BUILD}/teardown.sh" "${WIN_BUILD}/teardown.sh"
cp "${LINUX_BUILD}/multi-cluster.sh" "${WIN_BUILD}/multi-cluster.sh"
if [ -f "${ROOT_DIR}/docs/README-windows.md" ]; then
  cp "${ROOT_DIR}/docs/README-windows.md" "${WIN_BUILD}/README.md"
else
  cp "${PKG_DIR}/README.md" "${WIN_BUILD}/README.md"
fi

# Permissions
chmod 755 "${LINUX_BUILD}/bin/"* "${LINUX_BUILD}/scripts/"*.sh "${LINUX_BUILD}"/*.sh
chmod 755 "${WIN_BUILD}/bin/"* "${WIN_BUILD}/scripts/"* "${WIN_BUILD}"/*.sh "${WIN_BUILD}"/*.ps1 "${WIN_BUILD}"/*.bat 2>/dev/null || true

# Generate sha256sums.txt for each
generate_checksums() {
  local target_dir="$1"
  local manifest="${target_dir}/sha256sums.txt"
  rm -f "${manifest}"
  (
    cd "${target_dir}"
    find . -type f ! -name "sha256sums.txt" -print0 | sort -z | xargs -0 sha256sum | sed 's|\./||' > sha256sums.txt
  )
}
generate_checksums "${LINUX_BUILD}"
generate_checksums "${WIN_BUILD}"

echo ""
echo "=== [4/5] Packaging Tarball Distributions ==="
(
  cd "${BUILD_DIR}"
  tar -czf "${DIST_DIR}/airgap-kind-zarf-linux-amd64.tar.gz" airgap-kind-zarf-linux-amd64
  rm -rf "${LINUX_BUILD}"
  tar -czf "${DIST_DIR}/airgap-kind-zarf-windows-amd64.tar.gz" airgap-kind-zarf-windows-amd64
  rm -rf "${WIN_BUILD}"
)

echo ""
echo "=== [5/5] Building Standalone Zarf Package ==="
mkdir -p "${PKG_DIR}/bin" "${PKG_DIR}/images"
cp "${DOWNLOADS_DIR}/kind-linux-amd64" "${PKG_DIR}/bin/kind"
cp "${DOWNLOADS_DIR}/kind-windows-amd64.exe" "${PKG_DIR}/bin/kind.exe"
cp "${DOWNLOADS_DIR}/kubectl-linux-amd64" "${PKG_DIR}/bin/kubectl"
cp "${DOWNLOADS_DIR}/kubectl-windows-amd64.exe" "${PKG_DIR}/bin/kubectl.exe"
cp "${NODE_TAR}" "${PKG_DIR}/images/kindest-node-v1.37.0.tar"

"${DOWNLOADS_DIR}/zarf_v0.87.0_Linux_amd64" package create "${PKG_DIR}" --confirm --output "${DIST_DIR}"

# Clean up copied binaries from source folder to keep git clean
rm -rf "${PKG_DIR}/bin" "${PKG_DIR}/images"

# Final Checksum Manifest
echo "Generating dist/SHA256SUMS.txt ..."
(
  cd "${DIST_DIR}"
  rm -f SHA256SUMS.txt
  find . -maxdepth 1 -type f ! -name "SHA256SUMS.txt" -print0 | sort -z | xargs -0 sha256sum | sed 's|\./||' > SHA256SUMS.txt
)
cp "${DIST_DIR}/SHA256SUMS.txt" "${ROOT_DIR}/SHA256SUMS.txt"

echo "=== Build Complete! Artifacts in ${DIST_DIR} ==="
cat "${DIST_DIR}/SHA256SUMS.txt"
