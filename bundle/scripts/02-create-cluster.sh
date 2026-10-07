#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

CLUSTER_NAME="${1:-airgap-cluster}"
CONFIG_FILE="${2:-${ROOT_DIR}/configs/kind-cluster.yaml}"

if cluster_exists "${CLUSTER_NAME}"; then
  echo "Cluster '${CLUSTER_NAME}' already exists."
else
  kind create cluster --name "${CLUSTER_NAME}" --config "${CONFIG_FILE}" --image "${NODE_IMAGE}"
fi
kubectl config use-context "kind-${CLUSTER_NAME}" >/dev/null
kubectl --context "kind-${CLUSTER_NAME}" wait --for=condition=Ready nodes --all --timeout=180s
