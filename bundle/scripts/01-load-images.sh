#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

CLI="$(container_cli)"
if "${CLI}" image inspect "${NODE_IMAGE}" >/dev/null 2>&1; then
  echo "${NODE_IMAGE} already loaded in ${CLI}."
  exit 0
fi
[[ -f "${NODE_IMAGE_TAR}" ]] || die "node image not found: ${NODE_IMAGE_TAR}"
echo "Loading ${NODE_IMAGE} into ${CLI}..."
"${CLI}" load -i "${NODE_IMAGE_TAR}"
