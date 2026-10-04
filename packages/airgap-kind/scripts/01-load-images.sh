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

echo "âœ“ Kind node image successfully loaded into ${CONTAINER_CLI}:"
${CONTAINER_CLI} images | grep -E "kindest/node|REPOSITORY" || true