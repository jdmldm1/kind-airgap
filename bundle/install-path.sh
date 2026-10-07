#!/usr/bin/env bash
# Persist the bundled tools (kind, kubectl, zarf) on PATH via your shell profile.
# Usage: install-path.sh [--remove]
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN="${DIR}/bin"
MARKER="# kind-box bundled tools"

case "$(basename "${SHELL:-bash}")" in
  zsh) PROFILE="${HOME}/.zshrc" ;;
  *)   PROFILE="${HOME}/.bashrc" ;;
esac
touch "${PROFILE}"

# Drop any previous entry so this is idempotent.
sed -i.bak "\|${MARKER}|d" "${PROFILE}" && rm -f "${PROFILE}.bak"

if [ "${1:-}" = "--remove" ]; then
  echo "Removed ${BIN} from ${PROFILE}. Open a new shell for it to take effect."
else
  echo "export PATH=\"${BIN}:\$PATH\" ${MARKER}" >> "${PROFILE}"
  echo "Added ${BIN} to PATH in ${PROFILE} (kind, kubectl, zarf)."
  echo "Open a new shell (or: source ${PROFILE}) for it to take effect."
fi
