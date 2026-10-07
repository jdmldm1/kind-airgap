#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

[[ -f "${ZARF_INIT_PKG}" ]] || die "Zarf init package not found: ${ZARF_INIT_PKG}"
zarf init "${ZARF_INIT_PKG}" --confirm "$@"
