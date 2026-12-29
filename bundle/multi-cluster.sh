#!/usr/bin/env bash
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ACTION="${1:-}"
[[ $# -gt 0 ]] && shift

case "${ACTION}" in
  up | down | test) exec bash "${DIR}/scripts/multi-cluster-${ACTION}.sh" "$@" ;;
  *)
    echo "Usage: $0 {up|down|test} [options]" >&2; exit 1
    ;;
esac
