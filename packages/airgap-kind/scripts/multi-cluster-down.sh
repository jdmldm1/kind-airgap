#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
export PATH="${ROOT_DIR}/bin:${PATH}"

CLUSTERS=()
ARCHIVE=""

usage() {
  cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Tear down provisioned multi-cluster Kind environments.

Options:
  -c, --clusters NAMES       Comma-separated list of cluster names to delete
  -a, --archive PATH         Delete clusters defined in the specified .zip or .tar archive
  --all                      Delete all clusters discovered in Kind
  -h, --help                 Show this message
EOF
  exit 0
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -c|--clusters)
      IFS=',' read -r -a CLUSTERS <<< "$2"
      shift 2
      ;;
    -a|--archive|--from-archive)
      ARCHIVE="$2"
      shift 2
      ;;
    --all)
      while IFS= read -r c; do
        [[ -n "$c" ]] && CLUSTERS+=("$c")
      done < <(kind get clusters 2>/dev/null || true)
      shift
      ;;
    -h|--help)
      usage
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage
      ;;
  esac
done

if [[ -n "${ARCHIVE}" ]]; then
  ARCHIVE_BASE="$(basename "${ARCHIVE}")"
  ARCHIVE_NAME="${ARCHIVE_BASE%.*}"
  ARCHIVE_NAME="${ARCHIVE_NAME%.tar}"
  EXTRACT_DIR="${ROOT_DIR}/configs/imported/${ARCHIVE_NAME}"
  if [[ -d "${EXTRACT_DIR}" ]]; then
    while IFS= read -r y; do
      C_NAME=$(grep -E '^[[:space:]]*name:' "${y}" | head -n1 | awk '{print $2}' || true)
      if [[ -z "${C_NAME}" ]]; then
        C_NAME="$(basename "${y}" | sed -E 's/\.(yaml|yml)$//')"
      fi
      CLUSTERS+=("${C_NAME}")
    done < <(find "${EXTRACT_DIR}" -type f \( -name "*.yaml" -o -name "*.yml" \))
  fi
fi

if [[ ${#CLUSTERS[@]} -eq 0 ]]; then
  while IFS= read -r c; do
    [[ -n "$c" ]] && CLUSTERS+=("$c")
  done < <(kind get clusters 2>/dev/null || true)
fi

if [[ ${#CLUSTERS[@]} -eq 0 ]]; then
  echo "No active Kind clusters found to delete."
  exit 0
fi

echo "=== Deleting Kind Clusters: ${CLUSTERS[*]} ==="
for C_NAME in "${CLUSTERS[@]}"; do
  echo "Deleting cluster: ${C_NAME} ..."
  kind delete cluster --name "${C_NAME}"
done

rm -rf "${ROOT_DIR}/configs/generated" 2>/dev/null || true
echo "✓ All specified clusters deleted cleanly."
