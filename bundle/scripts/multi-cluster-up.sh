#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

NAMES=()
COUNT=0
ARCHIVE=""
BASE_API_PORT=6441
BASE_HTTP_PORT=8081
BASE_HTTPS_PORT=8441
INIT_ZARF="none"

usage() {
  cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Provision interconnected Kind clusters with non-conflicting host ports.

Options:
  -a, --archive PATH    .zip, .tar, .tar.gz or .tgz archive of Kind configs
  -c, --clusters NAMES  Comma-separated cluster names (default: c1,c2)
  -n, --count N         Provision N clusters named cluster-1..cluster-N
  --base-api PORT       First host port for API servers (default: 6441)
  --base-http PORT      First host port for HTTP ingress (default: 8081)
  --base-https PORT     First host port for HTTPS ingress (default: 8441)
  --init-zarf MODE      none | first | all (default: none)
  -h, --help            Show this help
EOF
  exit "${1:-0}"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -a | --archive)
      ARCHIVE="$2"; shift 2
      ;;
    -c | --clusters)
      IFS=',' read -r -a NAMES <<<"$2"; shift 2
      ;;
    -n | --count)
      COUNT="$2"; shift 2
      ;;
    --base-api)
      BASE_API_PORT="$2"; shift 2
      ;;
    --base-http)
      BASE_HTTP_PORT="$2"; shift 2
      ;;
    --base-https)
      BASE_HTTPS_PORT="$2"; shift 2
      ;;
    --init-zarf)
      INIT_ZARF="$2"; shift 2
      ;;
    -h | --help) usage ;;
    *)
      echo "Unknown option: $1" >&2
      usage 1
      ;;
  esac
done

case "${INIT_ZARF}" in none | first | all) ;; *) die "--init-zarf must be none, first or all" ;; esac

CLUSTERS=()
declare -A CONFIG API_PORT HTTP_PORT HTTPS_PORT NODE_PORT POD_SUBNET SVC_SUBNET NODE_IP

add_cluster() {
  local name="$1" i=$((${#CLUSTERS[@]} + 1))
  ((i <= 15)) || die "at most 15 clusters are supported"
  CLUSTERS+=("${name}")
  CONFIG[$name]="${GEN_DIR}/kind-${name}.yaml"
  API_PORT[$name]=$((BASE_API_PORT + i - 1))
  HTTP_PORT[$name]=$((BASE_HTTP_PORT + i - 1))
  HTTPS_PORT[$name]=$((BASE_HTTPS_PORT + i - 1))
  NODE_PORT[$name]=$((30000 + i * 100))
  POD_SUBNET[$name]="10.$((240 + i)).0.0/16"
  SVC_SUBNET[$name]="10.$((90 + i)).0.0/16"
}

write_config() {
  local n="$1"
  cat >"${CONFIG[$n]}" <<YAML
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
name: ${n}
networking:
  podSubnet: "${POD_SUBNET[$n]}"
  serviceSubnet: "${SVC_SUBNET[$n]}"
  apiServerPort: ${API_PORT[$n]}
nodes:
- role: control-plane
  image: ${NODE_IMAGE}
  extraPortMappings:
  - containerPort: 80
    hostPort: ${HTTP_PORT[$n]}
    protocol: TCP
  - containerPort: 443
    hostPort: ${HTTPS_PORT[$n]}
    protocol: TCP
  - containerPort: ${NODE_PORT[$n]}
    hostPort: ${NODE_PORT[$n]}
    protocol: TCP
YAML
}

# Archive configs keep their own layout; only the name, networking and node image are filled in.
import_config() {
  local src="$1" n="$2"
  {
    grep -q '^name:' "${src}" || echo "name: ${n}"
    if ! grep -q '^networking:' "${src}"; then
      echo "networking:"
      echo "  podSubnet: \"${POD_SUBNET[$n]}\""
      echo "  serviceSubnet: \"${SVC_SUBNET[$n]}\""
      echo "  apiServerPort: ${API_PORT[$n]}"
    fi
    if grep -q 'image:' "${src}"; then
      cat "${src}"
    else
      sed -E "s|^([[:space:]]*)-([[:space:]]*)role:(.*)$|&\n\1 \2image: ${NODE_IMAGE}|" "${src}"
    fi
  } >"${CONFIG[$n]}"
}

bash "${SCRIPT_DIR}/01-load-images.sh"
mkdir -p "${GEN_DIR}"

if [[ -n "${ARCHIVE}" ]]; then
  [[ -f "${ARCHIVE}" ]] || die "archive not found: ${ARCHIVE}"
  ARCHIVE_NAME="$(basename "${ARCHIVE}")"
  ARCHIVE_NAME="${ARCHIVE_NAME%.*}"
  EXTRACT_DIR="${ROOT_DIR}/configs/imported/${ARCHIVE_NAME%.tar}"
  rm -rf "${EXTRACT_DIR}"
  mkdir -p "${EXTRACT_DIR}"
  if [[ "${ARCHIVE}" == *.zip ]] && command -v unzip >/dev/null 2>&1; then
    unzip -q -o "${ARCHIVE}" -d "${EXTRACT_DIR}"
  elif [[ "${ARCHIVE}" == *.zip ]] && command -v python3 >/dev/null 2>&1; then
    python3 -m zipfile -e "${ARCHIVE}" "${EXTRACT_DIR}"
  else
    tar -xf "${ARCHIVE}" -C "${EXTRACT_DIR}"
  fi

  mapfile -t YAML_FILES < <(find "${EXTRACT_DIR}" -type f \( -name '*.yaml' -o -name '*.yml' \) | sort)
  [[ ${#YAML_FILES[@]} -gt 0 ]] || die "no .yaml or .yml files found in ${ARCHIVE}"
  for f in "${YAML_FILES[@]}"; do
    n="$(sed -nE 's/^name:[[:space:]]*([^[:space:]#]+).*/\1/p' "$f" | head -n1)"
    [[ -n "$n" ]] || n="$(basename "${f%.*}")"
    add_cluster "$n"
    import_config "$f" "$n"
  done
else
  if ((COUNT > 0)); then
    NAMES=()
    for ((i = 1; i <= COUNT; i++)); do NAMES+=("cluster-$i"); done
  elif [[ ${#NAMES[@]} -eq 0 ]]; then
    NAMES=(c1 c2)
  fi
  for n in "${NAMES[@]}"; do
    add_cluster "$n"
    write_config "$n"
  done
fi

CLI="$(container_cli)"
for n in "${CLUSTERS[@]}"; do
  if cluster_exists "$n"; then
    echo "Cluster '$n' already exists."
  else
    kind create cluster --config "${CONFIG[$n]}" --wait 90s
  fi
  NODE_IP[$n]="$("${CLI}" inspect "${n}-control-plane" --format '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}')"
done

echo "Adding cross-cluster routes..."
for src in "${CLUSTERS[@]}"; do
  for dst in "${CLUSTERS[@]}"; do
    [[ "$src" == "$dst" ]] && continue
    for net in "${POD_SUBNET[$dst]}" "${SVC_SUBNET[$dst]}"; do
      "${CLI}" exec "${src}-control-plane" ip route replace "$net" via "${NODE_IP[$dst]}" dev eth0
    done
  done
done

echo "Configuring *.mesh DNS in CoreDNS..."
HOSTS=""
for n in "${CLUSTERS[@]}"; do
  HOSTS+="            ${NODE_IP[$n]} ${n}-control-plane ${n}.mesh"$'\n'
done
for n in "${CLUSTERS[@]}"; do
  ctx="kind-${n}"
  corefile="${GEN_DIR}/Corefile-${n}"
  kubectl --context "$ctx" -n kube-system get configmap coredns -o jsonpath='{.data.Corefile}' \
    | HOSTS="${HOSTS}" awk '
        /^ *hosts \{ # mesh$/ { skip = 1; next }
        skip && /^ *\}$/ { skip = 0; next }
        skip { next }
        /kubernetes cluster\.local/ { printf "        hosts { # mesh\n%s            fallthrough\n        }\n", ENVIRON["HOSTS"] }
        { print }' >"${corefile}"
  kubectl --context "$ctx" -n kube-system create configmap coredns --from-file=Corefile="${corefile}" \
    --dry-run=client -o yaml | kubectl --context "$ctx" apply -f - >/dev/null
  kubectl --context "$ctx" -n kube-system rollout restart deployment/coredns >/dev/null
  rm -f "${corefile}"
done

if [[ "${INIT_ZARF}" != "none" ]]; then
  ZARF_TARGETS=("${CLUSTERS[@]}")
  [[ "${INIT_ZARF}" == "first" ]] && ZARF_TARGETS=("${CLUSTERS[0]}")
  for n in "${ZARF_TARGETS[@]}"; do
    kubectl config use-context "kind-${n}" >/dev/null
    bash "${SCRIPT_DIR}/03-init-zarf.sh"
  done
fi

{
  printf '\n%-14s %-20s %-15s %-6s %-6s %-6s %-9s %s\n' CLUSTER CONTEXT NODE-IP API HTTP HTTPS NODEPORT POD-SUBNET
  for n in "${CLUSTERS[@]}"; do
    printf '%-14s %-20s %-15s %-6s %-6s %-6s %-9s %s\n' "$n" "kind-$n" "${NODE_IP[$n]}" \
      "${API_PORT[$n]}" "${HTTP_PORT[$n]}" "${HTTPS_PORT[$n]}" "${NODE_PORT[$n]}" "${POD_SUBNET[$n]}"
  done
  echo
  echo "Clusters resolve each other as <cluster>.mesh. Pod and service subnets are routed between nodes."
} | tee "${GEN_DIR}/topology.txt"
