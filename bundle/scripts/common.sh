# shellcheck shell=bash
# shellcheck disable=SC2034  # variables are consumed by the scripts that source this file
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
export PATH="${ROOT_DIR}/bin:${PATH}"

NODE_IMAGE="kindest/node:v1.37.0"
NODE_IMAGE_TAR="${ROOT_DIR}/images/kindest-node-v1.37.0.tar"
ZARF_INIT_PKG="${ROOT_DIR}/zarf-packages/zarf-init-amd64-v0.87.0.tar.zst"
GEN_DIR="${ROOT_DIR}/configs/generated"

die() {
  echo "Error: $*" >&2
  exit 1
}

container_cli() {
  if command -v docker >/dev/null 2>&1; then
    echo docker
  elif command -v podman >/dev/null 2>&1; then
    echo podman
  else
    die "neither docker nor podman found in PATH"
  fi
}

kind_clusters() {
  kind get clusters 2>/dev/null || true
}

cluster_exists() {
  grep -qx "$1" < <(kind_clusters)
}

generated_clusters() {
  local f
  for f in "${GEN_DIR}"/kind-*.yaml; do
    [[ -f "$f" ]] || continue
    f="$(basename "$f" .yaml)"
    echo "${f#kind-}"
  done
}
