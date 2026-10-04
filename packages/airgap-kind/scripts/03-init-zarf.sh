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

echo "âœ“ Zarf successfully initialized!"
zarf package list