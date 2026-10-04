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

echo "âœ“ Airgap Kind cluster is Ready!"
kubectl get nodes -o wide