#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
export PATH="${ROOT_DIR}/bin:${PATH}"

CLUSTER_NAME="${ZARF_VAR_CLUSTER_NAME:-airgap-cluster}"
CLUSTER_COUNT="${ZARF_VAR_CLUSTER_COUNT:-1}"
BASE_API_PORT="${ZARF_VAR_BASE_API_PORT:-6441}"
BASE_HTTP_PORT="${ZARF_VAR_BASE_HTTP_PORT:-8081}"
BASE_HTTPS_PORT="${ZARF_VAR_BASE_HTTPS_PORT:-8441}"

echo "=========================================================="
echo "      Zarf Airgap Kind Cluster Provisioner Hook           "
echo "=========================================================="
echo "Cluster Name  : ${CLUSTER_NAME}"
echo "Cluster Count : ${CLUSTER_COUNT}"
echo "Base API Port : ${BASE_API_PORT}"
echo "Base HTTP Port: ${BASE_HTTP_PORT}"
echo "=========================================================="

CONFIGS_ARCHIVE="${ZARF_VAR_CONFIGS_ARCHIVE:-}"

if [ -n "${CONFIGS_ARCHIVE}" ]; then
  echo "Provisioning clusters from archive: ${CONFIGS_ARCHIVE} ..."
  "${SCRIPT_DIR}/multi-cluster-up.sh" \
    --archive "${CONFIGS_ARCHIVE}" \
    --base-api "${BASE_API_PORT}" \
    --base-http "${BASE_HTTP_PORT}" \
    --base-https "${BASE_HTTPS_PORT}"
elif [ "${CLUSTER_COUNT}" -gt 1 ]; then
  echo "Provisioning ${CLUSTER_COUNT} interconnected clusters via multi-cluster mesh..."
  "${SCRIPT_DIR}/multi-cluster-up.sh" \
    --count "${CLUSTER_COUNT}" \
    --base-api "${BASE_API_PORT}" \
    --base-http "${BASE_HTTP_PORT}" \
    --base-https "${BASE_HTTPS_PORT}"
else
  echo "Provisioning single standalone airgap Kind cluster: ${CLUSTER_NAME} ..."
  "${SCRIPT_DIR}/01-load-images.sh"
  "${SCRIPT_DIR}/02-create-cluster.sh" "${CLUSTER_NAME}" "${ROOT_DIR}/configs/kind-cluster.yaml"
fi

echo ""
echo "=========================================================="
echo "  ✓ Kind Cluster Provisioning via Zarf Complete!          "
echo "=========================================================="
echo "You can now initialize Zarf on your new cluster using:"
echo "  zarf init --confirm"
echo "=========================================================="
