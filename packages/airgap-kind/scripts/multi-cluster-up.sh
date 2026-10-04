#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
export PATH="${ROOT_DIR}/bin:${PATH}"

# Defaults
CLUSTERS=()
COUNT=0
ARCHIVE=""
BASE_API_PORT=6441
BASE_HTTP_PORT=8081
BASE_HTTPS_PORT=8441
INIT_ZARF="none" # none | first | all

usage() {
  cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Quickly provision one-to-many interconnected Kind clusters with non-conflicting exposed ports.
Supports passing a .zip or .tar/.tar.gz bundle of custom Kind configurations.

Options:
  -a, --archive PATH         Path to a .zip, .tar, .tar.gz, or .tgz archive containing Kind configs
  -c, --clusters NAMES       Comma-separated list of cluster names (e.g. "c1,c2")
  -n, --count N              Provision N clusters named "cluster-1"..."cluster-N"
  --base-api PORT            Base host port for Kube API servers (default: 6441)
  --base-http PORT           Base host port for HTTP ingress (default: 8081)
  --base-https PORT          Base host port for HTTPS ingress (default: 8441)
  --init-zarf MODE           Zarf initialization mode: "none", "first" (mgmt hub), or "all" (default: none)
  -h, --help                 Show this help message

Examples:
  ./scripts/multi-cluster-up.sh --archive ./my-clusters.zip
  ./scripts/multi-cluster-up.sh --archive ./configs.tar.gz
  ./scripts/multi-cluster-up.sh --clusters mgmt,workload-1,workload-2
  ./scripts/multi-cluster-up.sh --count 3 --init-zarf first
EOF
  exit 0
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -a|--archive|--from-archive)
      ARCHIVE="$2"
      shift 2
      ;;
    -c|--clusters)
      IFS=',' read -r -a CLUSTERS <<< "$2"
      shift 2
      ;;
    -n|--count)
      COUNT="$2"
      shift 2
      ;;
    --base-api)
      BASE_API_PORT="$2"
      shift 2
      ;;
    --base-http)
      BASE_HTTP_PORT="$2"
      shift 2
      ;;
    --base-https)
      BASE_HTTPS_PORT="$2"
      shift 2
      ;;
    --init-zarf)
      INIT_ZARF="$2"
      shift 2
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

# 1. Load offline node image
"${SCRIPT_DIR}/01-load-images.sh"

GEN_DIR="${ROOT_DIR}/configs/generated"
mkdir -p "${GEN_DIR}"

declare -a TARGET_CLUSTERS=()
declare -A CONFIG_FILES=()
declare -A API_PORTS=()
declare -A HTTP_PORTS=()
declare -A HTTPS_PORTS=()
declare -A NODEPORT_BASES=()
declare -A POD_SUBNETS=()
declare -A SVC_SUBNETS=()

if [[ -n "${ARCHIVE}" ]]; then
  if [[ ! -f "${ARCHIVE}" ]]; then
    echo "Error: Configs archive not found: ${ARCHIVE}" >&2
    exit 1
  fi
  ARCHIVE_BASE="$(basename "${ARCHIVE}")"
  ARCHIVE_NAME="${ARCHIVE_BASE%.*}"
  ARCHIVE_NAME="${ARCHIVE_NAME%.tar}"
  EXTRACT_DIR="${ROOT_DIR}/configs/imported/${ARCHIVE_NAME}"
  rm -rf "${EXTRACT_DIR}"
  mkdir -p "${EXTRACT_DIR}"

  echo "=== Unpacking Kind Configs Archive: ${ARCHIVE} ==="
  if [[ "${ARCHIVE}" =~ \.zip$ ]]; then
    if command -v unzip >/dev/null 2>&1; then
      unzip -q -o "${ARCHIVE}" -d "${EXTRACT_DIR}"
    elif command -v python3 >/dev/null 2>&1; then
      python3 -c "import zipfile; zipfile.ZipFile('${ARCHIVE}').extractall('${EXTRACT_DIR}')"
    else
      tar -xf "${ARCHIVE}" -C "${EXTRACT_DIR}"
    fi
  else
    tar -xf "${ARCHIVE}" -C "${EXTRACT_DIR}"
  fi

  YAML_FILES=()
  while IFS= read -r f; do
    [[ -n "$f" ]] && YAML_FILES+=("$f")
  done < <(find "${EXTRACT_DIR}" -type f \( -name "*.yaml" -o -name "*.yml" \) | sort)

  if [[ ${#YAML_FILES[@]} -eq 0 ]]; then
    echo "Error: No .yaml or .yml Kind configuration files found in archive: ${ARCHIVE}" >&2
    exit 1
  fi

  echo "Discovered ${#YAML_FILES[@]} Kind configuration(s) in archive."

  IDX=1
  for Y_FILE in "${YAML_FILES[@]}"; do
    C_NAME=$(grep -E '^[[:space:]]*name:' "${Y_FILE}" | head -n1 | awk '{print $2}' || true)
    if [[ -z "${C_NAME}" ]]; then
      C_NAME="$(basename "${Y_FILE}" | sed -E 's/\.(yaml|yml)$//')"
    fi
    TARGET_CLUSTERS+=("${C_NAME}")

    API_PORT=$((BASE_API_PORT + IDX - 1))
    HTTP_PORT=$((BASE_HTTP_PORT + IDX - 1))
    HTTPS_PORT=$((BASE_HTTPS_PORT + IDX - 1))
    NODEPORT_BASE=$((30000 + (IDX * 100)))
    POD_SUBNET="10.24${IDX}.0.0/16"
    SVC_SUBNET="10.9${IDX}.0.0/16"

    TARGET_CFG="${GEN_DIR}/kind-${C_NAME}.yaml"
    
    # Process YAML: ensure name, networking, and airgap node image
    HAS_NETWORKING=$(grep -E '^[[:space:]]*networking:' "${Y_FILE}" || true)
    HAS_NAME=$(grep -E '^[[:space:]]*name:' "${Y_FILE}" || true)

    {
      if [[ -z "${HAS_NAME}" ]]; then
        echo "name: ${C_NAME}"
      fi
      if [[ -z "${HAS_NETWORKING}" ]]; then
        echo "networking:"
        echo "  podSubnet: \"${POD_SUBNET}\""
        echo "  serviceSubnet: \"${SVC_SUBNET}\""
        echo "  apiServerPort: ${API_PORT}"
      fi
      while IFS= read -r line; do
        echo "$line"
        if echo "$line" | grep -qE '^[[:space:]]*-[[:space:]]*role:[[:space:]]*(control-plane|worker)'; then
          echo "  image: kindest/node:v1.37.0"
        fi
      done < "${Y_FILE}"
    } > "${TARGET_CFG}"

    CONFIG_FILES["$C_NAME"]="${TARGET_CFG}"
    API_PORTS["$C_NAME"]="$API_PORT"
    HTTP_PORTS["$C_NAME"]="$HTTP_PORT"
    HTTPS_PORTS["$C_NAME"]="$HTTPS_PORT"
    NODEPORT_BASES["$C_NAME"]="$NODEPORT_BASE"
    POD_SUBNETS["$C_NAME"]="$POD_SUBNET"
    SVC_SUBNETS["$C_NAME"]="$SVC_SUBNET"

    IDX=$((IDX + 1))
  done
elif [[ "${COUNT}" -gt 0 ]]; then
  for ((i=1; i<=COUNT; i++)); do
    C_NAME="cluster-$i"
    TARGET_CLUSTERS+=("${C_NAME}")

    API_PORT=$((BASE_API_PORT + i - 1))
    HTTP_PORT=$((BASE_HTTP_PORT + i - 1))
    HTTPS_PORT=$((BASE_HTTPS_PORT + i - 1))
    NODEPORT_BASE=$((30000 + (i * 100)))
    POD_SUBNET="10.24${i}.0.0/16"
    SVC_SUBNET="10.9${i}.0.0/16"

    TARGET_CFG="${GEN_DIR}/kind-${C_NAME}.yaml"
    cat <<YAML > "${TARGET_CFG}"
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
name: ${C_NAME}
networking:
  podSubnet: "${POD_SUBNET}"
  serviceSubnet: "${SVC_SUBNET}"
  apiServerPort: ${API_PORT}
nodes:
- role: control-plane
  image: kindest/node:v1.37.0
  extraPortMappings:
  - containerPort: 80
    hostPort: ${HTTP_PORT}
    protocol: TCP
  - containerPort: 443
    hostPort: ${HTTPS_PORT}
    protocol: TCP
  - containerPort: ${NODEPORT_BASE}
    hostPort: ${NODEPORT_BASE}
    protocol: TCP
YAML
    CONFIG_FILES["$C_NAME"]="${TARGET_CFG}"
    API_PORTS["$C_NAME"]="$API_PORT"
    HTTP_PORTS["$C_NAME"]="$HTTP_PORT"
    HTTPS_PORTS["$C_NAME"]="$HTTPS_PORT"
    NODEPORT_BASES["$C_NAME"]="$NODEPORT_BASE"
    POD_SUBNETS["$C_NAME"]="$POD_SUBNET"
    SVC_SUBNETS["$C_NAME"]="$SVC_SUBNET"
  done
else
  if [[ ${#CLUSTERS[@]} -eq 0 ]]; then
    CLUSTERS=("c1" "c2")
  fi
  IDX=1
  for C_NAME in "${CLUSTERS[@]}"; do
    TARGET_CLUSTERS+=("${C_NAME}")

    API_PORT=$((BASE_API_PORT + IDX - 1))
    HTTP_PORT=$((BASE_HTTP_PORT + IDX - 1))
    HTTPS_PORT=$((BASE_HTTPS_PORT + IDX - 1))
    NODEPORT_BASE=$((30000 + (IDX * 100)))
    POD_SUBNET="10.24${IDX}.0.0/16"
    SVC_SUBNET="10.9${IDX}.0.0/16"

    TARGET_CFG="${GEN_DIR}/kind-${C_NAME}.yaml"
    cat <<YAML > "${TARGET_CFG}"
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
name: ${C_NAME}
networking:
  podSubnet: "${POD_SUBNET}"
  serviceSubnet: "${SVC_SUBNET}"
  apiServerPort: ${API_PORT}
nodes:
- role: control-plane
  image: kindest/node:v1.37.0
  extraPortMappings:
  - containerPort: 80
    hostPort: ${HTTP_PORT}
    protocol: TCP
  - containerPort: 443
    hostPort: ${HTTPS_PORT}
    protocol: TCP
  - containerPort: ${NODEPORT_BASE}
    hostPort: ${NODEPORT_BASE}
    protocol: TCP
YAML
    CONFIG_FILES["$C_NAME"]="${TARGET_CFG}"
    API_PORTS["$C_NAME"]="$API_PORT"
    HTTP_PORTS["$C_NAME"]="$HTTP_PORT"
    HTTPS_PORTS["$C_NAME"]="$HTTPS_PORT"
    NODEPORT_BASES["$C_NAME"]="$NODEPORT_BASE"
    POD_SUBNETS["$C_NAME"]="$POD_SUBNET"
    SVC_SUBNETS["$C_NAME"]="$SVC_SUBNET"

    IDX=$((IDX + 1))
  done
fi

echo "=========================================================="
echo "    Airgap Multi-Cluster Provisioner & Interconnect       "
echo "=========================================================="
echo "Target Clusters : ${TARGET_CLUSTERS[*]}"
echo "Base API Port   : ${BASE_API_PORT}"
echo "Base HTTP Port  : ${BASE_HTTP_PORT}"
echo "Base HTTPS Port : ${BASE_HTTPS_PORT}"
echo "Zarf Init Mode  : ${INIT_ZARF}"
echo "=========================================================="

declare -A NODE_CONTAINERS=()
declare -A NODE_IPS=()

for C_NAME in "${TARGET_CLUSTERS[@]}"; do
  CONFIG_FILE="${CONFIG_FILES[$C_NAME]}"
  echo ""
  echo "--- Provisioning Cluster: ${C_NAME} ---"
  if kind get clusters 2>/dev/null | grep -q "^${C_NAME}$"; then
    echo "Cluster '${C_NAME}' already exists, skipping creation."
  else
    kind create cluster --config "${CONFIG_FILE}" --wait 90s
  fi

  NODE_CTR="${C_NAME}-control-plane"
  NODE_IP="$(docker inspect "${NODE_CTR}" --format '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}')"
  NODE_CONTAINERS["$C_NAME"]="$NODE_CTR"
  NODE_IPS["$C_NAME"]="$NODE_IP"
done

# Inter-Cluster Kernel Routing
echo ""
echo "=== Establishing Inter-Cluster Kernel Routing (Docker Bridge) ==="
for SRC in "${TARGET_CLUSTERS[@]}"; do
  SRC_CTR="${NODE_CONTAINERS[$SRC]}"
  for DST in "${TARGET_CLUSTERS[@]}"; do
    if [[ "$SRC" != "$DST" ]]; then
      DST_IP="${NODE_IPS[$DST]}"
      DST_POD_NET="${POD_SUBNETS[$DST]}"
      DST_SVC_NET="${SVC_SUBNETS[$DST]}"

      docker exec "${SRC_CTR}" ip route replace "${DST_POD_NET}" via "${DST_IP}" dev eth0 2>/dev/null || \
      docker exec "${SRC_CTR}" ip route add "${DST_POD_NET}" via "${DST_IP}" dev eth0 2>/dev/null || true

      docker exec "${SRC_CTR}" ip route replace "${DST_SVC_NET}" via "${DST_IP}" dev eth0 2>/dev/null || \
      docker exec "${SRC_CTR}" ip route add "${DST_SVC_NET}" via "${DST_IP}" dev eth0 2>/dev/null || true
    fi
  done
done
echo "✓ Inter-cluster static routes active across all nodes."

# CoreDNS Cross-Cluster Mesh Discovery
echo ""
echo "=== Configuring Cross-Cluster Mesh DNS Resolution ==="
HOSTS_BLOCK=""
for C_NAME in "${TARGET_CLUSTERS[@]}"; do
  HOSTS_BLOCK="${HOSTS_BLOCK}        ${NODE_IPS[$C_NAME]} ${NODE_CONTAINERS[$C_NAME]} ${C_NAME}.mesh\n"
done

for C_NAME in "${TARGET_CLUSTERS[@]}"; do
  CONTEXT="kind-${C_NAME}"
  if kubectl --context "${CONTEXT}" get configmap coredns -n kube-system >/dev/null 2>&1; then
    CURRENT_COREFILE="$(kubectl --context "${CONTEXT}" get configmap coredns -n kube-system -o jsonpath='{.data.Corefile}')"
    if ! echo "${CURRENT_COREFILE}" | grep -q "\.mesh"; then
      UPDATED_COREFILE="$(echo "${CURRENT_COREFILE}" | awk -v block="$(echo -e "${HOSTS_BLOCK}")" '
        /kubernetes cluster\.local/ {
          print "        hosts {"
          print block
          print "            fallthrough"
          print "        }"
        }
        { print }
      ')"
      kubectl --context "${CONTEXT}" create configmap coredns -n kube-system \
        --from-literal=Corefile="${UPDATED_COREFILE}" --dry-run=client -o yaml | \
        kubectl --context "${CONTEXT}" apply -f - >/dev/null 2>&1 || true
      kubectl --context "${CONTEXT}" rollout restart -n kube-system deployment/coredns >/dev/null 2>&1 || true
    fi
  fi
done
echo "✓ Cross-cluster DNS discovery (*.mesh) configured in CoreDNS."

# Optional Zarf Initialization
if [[ "${INIT_ZARF}" != "none" ]]; then
  echo ""
  echo "=== Initializing Zarf Packages ==="
  if [[ "${INIT_ZARF}" == "first" ]]; then
    FIRST_CLUSTER="${TARGET_CLUSTERS[0]}"
    echo "Initializing Zarf on primary management cluster: ${FIRST_CLUSTER} ..."
    kubectl config use-context "kind-${FIRST_CLUSTER}"
    "${SCRIPT_DIR}/03-init-zarf.sh"
  elif [[ "${INIT_ZARF}" == "all" ]]; then
    for C_NAME in "${TARGET_CLUSTERS[@]}"; do
      echo "Initializing Zarf on cluster: ${C_NAME} ..."
      kubectl config use-context "kind-${C_NAME}"
      "${SCRIPT_DIR}/03-init-zarf.sh"
    done
  fi
fi

# Topology Summary Table
TOPOLOGY_FILE="${GEN_DIR}/topology.txt"
cat <<EOF | tee "${TOPOLOGY_FILE}"

==============================================================================================================
                                  AIRGAP MULTI-CLUSTER TOPOLOGY MAP
==============================================================================================================
Cluster      Context        Node Docker IP   API Port   HTTP Port   HTTPS Port   NodePort   Pod Subnet
--------------------------------------------------------------------------------------------------------------
EOF

for C_NAME in "${TARGET_CLUSTERS[@]}"; do
  printf "%-12s %-14s %-16s %-10s %-11s %-12s %-10s %-15s\n" \
    "${C_NAME}" \
    "kind-${C_NAME}" \
    "${NODE_IPS[$C_NAME]}" \
    "${API_PORTS[$C_NAME]}" \
    "${HTTP_PORTS[$C_NAME]}" \
    "${HTTPS_PORTS[$C_NAME]}" \
    "${NODEPORT_BASES[$C_NAME]}" \
    "${POD_SUBNETS[$C_NAME]}" | tee -a "${TOPOLOGY_FILE}"
done

cat <<EOF | tee -a "${TOPOLOGY_FILE}"
==============================================================================================================
Cross-Cluster Communication:
  1. DNS Mesh Address  : <cluster-name>.mesh  (e.g., http://${TARGET_CLUSTERS[0]}.mesh:80)
  2. NodePort Access   : <cluster-name>-control-plane:<nodePort>
  3. Direct Pod IP     : Pods route directly to Pod IPs across clusters over Docker bridge
  4. Workstation/Host  : Access clusters locally at http://localhost:<HTTP-Port>

Switch Active Context : kubectl config use-context kind-<cluster-name>
Test Connectivity     : ${SCRIPT_DIR}/multi-cluster-test.sh
Teardown Clusters     : ${SCRIPT_DIR}/multi-cluster-down.sh -c ${TARGET_CLUSTERS[*]// /,}
==============================================================================================================
EOF
