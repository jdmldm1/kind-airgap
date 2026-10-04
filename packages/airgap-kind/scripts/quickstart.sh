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
echo "  âœ“ Bootstrap Complete! Cluster and Zarf Ready for Use    "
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