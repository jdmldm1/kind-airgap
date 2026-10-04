#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
export PATH="${ROOT_DIR}/bin:${PATH}"

CLUSTER_NAME="${ZARF_VAR_CLUSTER_NAME:-airgap-cluster}"
CLUSTER_COUNT="${ZARF_VAR_CLUSTER_COUNT:-1}"

echo "=== Tearing down Kind cluster(s) provisioned by Zarf ==="
if [ "${CLUSTER_COUNT}" -gt 1 ]; then
  "${SCRIPT_DIR}/multi-cluster-down.sh" --all
else
  "${SCRIPT_DIR}/teardown.sh" "${CLUSTER_NAME}"
fi
echo "✓ Teardown complete."
