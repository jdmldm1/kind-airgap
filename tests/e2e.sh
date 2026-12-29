#!/usr/bin/env bash
# End-to-end test of dist/ on Linux: creates Kind clusters and deletes them on exit.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST="${ROOT}/dist"
WORK="$(mktemp -d)"
BUNDLE="${WORK}/airgap-kind-zarf-linux-amd64"
ZARF_PKG="$(ls "${DIST}"/zarf-package-airgap-kind-amd64-*.tar.zst)"
CLUSTERS=(e2e-single e2e-a e2e-b e2e-zarf cluster-1 cluster-2)
PORTS=(--base-api 7441 --base-http 7081 --base-https 7541)

step() {
  echo
  echo "== $*"
}
fail() {
  echo "FAIL: $*" >&2; exit 1
}
has_cluster() { grep -qx "$1" < <(kind get clusters 2>/dev/null); }

cleanup() {
  for c in "${CLUSTERS[@]}"; do
    if has_cluster "$c"; then kind delete cluster --name "$c"; fi
  done
  rm -rf "${WORK}"
}

tar -xzf "${DIST}/airgap-kind-zarf-linux-amd64.tar.gz" -C "${WORK}"
export PATH="${BUNDLE}/bin:${PATH}"
for c in "${CLUSTERS[@]}"; do
  if has_cluster "$c"; then fail "cluster $c already exists; delete it first"; fi
done
trap cleanup EXIT

step "Bundle checksums and permissions"
(cd "${BUNDLE}" && sha256sum -c --quiet sha256sums.txt)
for f in bin/kind bin/kubectl bin/zarf quickstart.sh teardown.sh multi-cluster.sh; do
  [[ -x "${BUNDLE}/$f" ]] || fail "$f is not executable"
done
if grep -l $'\r' "${BUNDLE}"/*.sh "${BUNDLE}"/scripts/*.sh; then fail "CRLF line endings in shell scripts"; fi

step "Quickstart"
"${BUNDLE}/quickstart.sh" e2e-single
kubectl --context kind-e2e-single -n zarf wait --for=condition=Available deployment --all --timeout=180s
"${BUNDLE}/teardown.sh" e2e-single

step "Multi-cluster from archive"
mkdir -p "${WORK}/configs"
for n in e2e-a e2e-b; do
  printf 'kind: Cluster\napiVersion: kind.x-k8s.io/v1alpha4\nname: %s\nnodes:\n- role: control-plane\n' "$n" >"${WORK}/configs/$n.yaml"
done
tar -czf "${WORK}/configs.tar.gz" -C "${WORK}/configs" .
"${BUNDLE}/multi-cluster.sh" up --archive "${WORK}/configs.tar.gz" "${PORTS[@]}"
"${BUNDLE}/multi-cluster.sh" test
"${BUNDLE}/multi-cluster.sh" down --archive "${WORK}/configs.tar.gz"
if has_cluster e2e-a || has_cluster e2e-b; then fail "archive clusters not deleted"; fi

step "Zarf package: single cluster"
mkdir -p "${WORK}/zarf" && cd "${WORK}/zarf"
zarf package deploy "${ZARF_PKG}" --set CLUSTER_NAME=e2e-zarf --confirm
has_cluster e2e-zarf || fail "e2e-zarf not created"
zarf package remove "${ZARF_PKG}" --confirm
if has_cluster e2e-zarf; then fail "e2e-zarf not deleted"; fi

step "Zarf package: two clusters"
rm -rf "${WORK}/zarf" && mkdir -p "${WORK}/zarf" && cd "${WORK}/zarf"
zarf package deploy "${ZARF_PKG}" --set CLUSTER_COUNT=2 --set BASE_API_PORT=7441 \
  --set BASE_HTTP_PORT=7081 --set BASE_HTTPS_PORT=7541 --confirm
bash kind-env/scripts/multi-cluster-test.sh
zarf package remove "${ZARF_PKG}" --confirm
if has_cluster cluster-1 || has_cluster cluster-2; then fail "zarf mesh clusters not deleted"; fi

step "All end-to-end tests passed"
