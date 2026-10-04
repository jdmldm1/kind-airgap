#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
export PATH="${ROOT_DIR}/bin:${PATH}"

CLUSTERS=()
while IFS= read -r c; do
  [[ -n "$c" ]] && CLUSTERS+=("$c")
done < <(kind get clusters 2>/dev/null || true)

if [[ ${#CLUSTERS[@]} -lt 2 ]]; then
  echo "Error: At least two Kind clusters are required to test cross-cluster communication."
  echo "Current clusters: ${CLUSTERS[*]:-none}"
  exit 1
fi

echo "=========================================================="
echo "    Running Multi-Cluster Cross-Connectivity Tests        "
echo "=========================================================="

C1="${CLUSTERS[0]}"
C2="${CLUSTERS[1]}"
CTR1="${C1}-control-plane"
CTR2="${C2}-control-plane"

echo "Testing Cluster 1 (${C1}) <---> Cluster 2 (${C2})"

echo -n "1. DNS Resolution of ${C2}.mesh from ${C1}: "
if docker exec "${CTR1}" getent hosts "${C2}.mesh" >/dev/null 2>&1; then
  echo "✓ PASS ($(docker exec "${CTR1}" getent hosts "${C2}.mesh"))"
else
  echo "✗ FAIL"
fi

echo -n "2. API Server Reachability (${C1} -> ${C2}:6443): "
if docker exec "${CTR1}" curl -sk -m 3 "https://${CTR2}:6443/version" >/dev/null 2>&1; then
  echo "✓ PASS (HTTP 200 OK)"
else
  echo "✗ FAIL"
fi

echo -n "3. Reverse API Server Reachability (${C2} -> ${C1}:6443): "
if docker exec "${CTR2}" curl -sk -m 3 "https://${CTR1}:6443/version" >/dev/null 2>&1; then
  echo "✓ PASS (HTTP 200 OK)"
else
  echo "✗ FAIL"
fi

echo -n "4. Host Port Access from Host Machine: "
# Read API ports
API1=$(docker inspect "${CTR1}" --format '{{(index (index .NetworkSettings.Ports "6443/tcp") 0).HostPort}}')
API2=$(docker inspect "${CTR2}" --format '{{(index (index .NetworkSettings.Ports "6443/tcp") 0).HostPort}}')

if curl -sk -m 3 "https://127.0.0.1:${API1}/version" >/dev/null 2>&1 && \
   curl -sk -m 3 "https://127.0.0.1:${API2}/version" >/dev/null 2>&1; then
  echo "✓ PASS (Host Ports: 127.0.0.1:${API1} & 127.0.0.1:${API2})"
else
  echo "✗ FAIL"
fi

echo "=========================================================="
echo "  ✓ Multi-Cluster Cross-Communication Tests Completed!    "
echo "=========================================================="
