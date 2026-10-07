#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

# Usage: multi-cluster-test.sh [CLUSTER...]   (default: clusters created by multi-cluster-up)
if [[ $# -gt 0 ]]; then
  read -r -a CLUSTERS <<< "${*//,/ }"
else
  mapfile -t CLUSTERS < <(generated_clusters)
fi
[[ ${#CLUSTERS[@]} -ge 2 ]] || die "need at least two clusters to test (found: ${CLUSTERS[*]:-none})"

CLI="$(container_cli)"
FAILED=0

check() {
  local label="$1"; shift
  if "$@" >/dev/null 2>&1; then
    echo "PASS  ${label}"
  else
    echo "FAIL  ${label}"
    FAILED=1
  fi
}

# Runs a TCP connect from a pod in cluster $1, using an image that ships inside the node.
pod_connect() {
  local from="$1" host="$2" port="$3" ctx="kind-$1" pod="mesh-probe-$RANDOM" image phase
  image="$("${CLI}" exec "${from}-control-plane" crictl images | awk '/local-path-helper/ {print $1 ":" $2; exit}')"
  kubectl --context "$ctx" run "$pod" --image="$image" --image-pull-policy=Never --restart=Never \
    --labels=zarf.dev/agent=ignore --command -- sh -c "exec 3<>/dev/tcp/${host}/${port}" >/dev/null
  for _ in $(seq 60); do
    phase="$(kubectl --context "$ctx" get pod "$pod" -o jsonpath='{.status.phase}')"
    [[ "$phase" == Succeeded || "$phase" == Failed ]] && break
    sleep 2
  done
  kubectl --context "$ctx" delete pod "$pod" --wait=false >/dev/null
  [[ "$phase" == Succeeded ]]
}

host_api() {
  local port
  port="$("${CLI}" port "$1-control-plane" 6443/tcp | head -n1)"
  curl -sk -m 5 "https://${port/0.0.0.0/127.0.0.1}/version" | grep -q gitVersion
}

for n in "${CLUSTERS[@]}"; do
  kubectl --context "kind-${n}" -n kube-system rollout status deployment/coredns --timeout=120s >/dev/null
done

for src in "${CLUSTERS[@]}"; do
  for dst in "${CLUSTERS[@]}"; do
    [[ "$src" == "$dst" ]] && continue
    dns_ip="$(kubectl --context "kind-${dst}" -n kube-system get svc kube-dns -o jsonpath='{.spec.clusterIP}')"
    dns_pod="$(kubectl --context "kind-${dst}" -n kube-system get endpointslices -l kubernetes.io/service-name=kube-dns -o jsonpath='{.items[0].endpoints[?(@.conditions.ready==true)].addresses[0]}' | cut -d' ' -f1)"
    check "${src} -> ${dst}.mesh:6443 (mesh DNS)" pod_connect "$src" "${dst}.mesh" 6443
    check "${src} -> ${dst} pod ${dns_pod}:53" pod_connect "$src" "$dns_pod" 53
    check "${src} -> ${dst} service ${dns_ip}:53" pod_connect "$src" "$dns_ip" 53
  done
  check "host -> ${src} API server" host_api "$src"
done

exit "${FAILED}"
