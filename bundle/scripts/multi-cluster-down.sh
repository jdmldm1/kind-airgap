#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

usage() {
  cat <<EOF2
Usage: $(basename "$0") [OPTIONS]

Delete clusters created by multi-cluster-up (default), or the ones selected below.

Options:
  -c, --clusters NAMES  Comma-separated cluster names
  -a, --archive PATH    Clusters defined in a previously provisioned archive
  --all                 Every Kind cluster on this host
  -h, --help            Show this help
EOF2
  exit "${1:-0}"
}

CLUSTERS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    -c | --clusters)
      IFS=',' read -r -a CLUSTERS <<<"$2"; shift 2
      ;;
    -a | --archive)
      name="$(basename "$2")"
      name="${name%.*}"
      dir="${ROOT_DIR}/configs/imported/${name%.tar}"
      [[ -d "$dir" ]] || die "no imported configs for $2"
      while IFS= read -r f; do
        n="$(sed -nE 's/^name:[[:space:]]*([^[:space:]#]+).*/\1/p' "$f" | head -n1)"
        CLUSTERS+=("${n:-$(basename "${f%.*}")}")
      done < <(find "$dir" -type f \( -name '*.yaml' -o -name '*.yml' \))
      shift 2
      ;;
    --all)
      mapfile -t CLUSTERS < <(kind_clusters); shift
      ;;
    -h | --help) usage ;;
    *)
      echo "Unknown option: $1" >&2
      usage 1
      ;;
  esac
done

[[ ${#CLUSTERS[@]} -gt 0 ]] || mapfile -t CLUSTERS < <(generated_clusters)
if [[ ${#CLUSTERS[@]} -eq 0 ]]; then
  echo "No clusters to delete."
  exit 0
fi

for n in "${CLUSTERS[@]}"; do
  kind delete cluster --name "$n"
  rm -f "${GEN_DIR}/kind-${n}.yaml"
done
[[ -n "$(generated_clusters)" ]] || rm -rf "${GEN_DIR}"
