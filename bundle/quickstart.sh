#!/usr/bin/env bash
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CLUSTER_NAME="${1:-airgap-cluster}"

bash "${DIR}/scripts/01-load-images.sh"
bash "${DIR}/scripts/02-create-cluster.sh" "${CLUSTER_NAME}" "${2:-}"
bash "${DIR}/scripts/03-init-zarf.sh"

echo
echo "Cluster '${CLUSTER_NAME}' is ready and Zarf is initialized."
echo "Bundled tools: export PATH=\"${DIR}/bin:\$PATH\""
echo "Persist PATH:  ${DIR}/install-path.sh"
echo "Tear down:    ${DIR}/teardown.sh ${CLUSTER_NAME}"
