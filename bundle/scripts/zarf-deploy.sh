#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

CLUSTER_NAME="${ZARF_VAR_CLUSTER_NAME:-airgap-cluster}"
CLUSTER_COUNT="${ZARF_VAR_CLUSTER_COUNT:-1}"
CONFIGS_ARCHIVE="${ZARF_VAR_CONFIGS_ARCHIVE:-}"
PORTS=(--base-api "${ZARF_VAR_BASE_API_PORT:-6441}" --base-http "${ZARF_VAR_BASE_HTTP_PORT:-8081}" --base-https "${ZARF_VAR_BASE_HTTPS_PORT:-8441}")

if [[ -n "${CONFIGS_ARCHIVE}" ]]; then
  bash "${SCRIPT_DIR}/multi-cluster-up.sh" --archive "${CONFIGS_ARCHIVE}" "${PORTS[@]}"
elif (( CLUSTER_COUNT > 1 )); then
  bash "${SCRIPT_DIR}/multi-cluster-up.sh" --count "${CLUSTER_COUNT}" "${PORTS[@]}"
else
  mkdir -p "${GEN_DIR}"
  cp "${ROOT_DIR}/configs/kind-cluster.yaml" "${GEN_DIR}/kind-${CLUSTER_NAME}.yaml"
  bash "${SCRIPT_DIR}/01-load-images.sh"
  bash "${SCRIPT_DIR}/02-create-cluster.sh" "${CLUSTER_NAME}" "${GEN_DIR}/kind-${CLUSTER_NAME}.yaml"
fi
