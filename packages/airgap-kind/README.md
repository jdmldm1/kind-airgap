# Airgap Kind Zarf Package (No Zarf / Zarf-Init Bundled)

This package is designed for environments where you **already have Docker and the Zarf CLI installed**, along with a `zarf-init` package, and simply want to rapidly provision airgap Kind clusters (single or multi-cluster mesh) via standard Zarf workflows.

## Package Specification (`zarf.yaml`)

```yaml
kind: ZarfPackageConfig
metadata:
  name: airgap-kind
  description: "Offline Kind Kubernetes cluster provisioner (single or multi-cluster mesh) without bundling Zarf or Zarf init"
  version: "0.33.0"
  architecture: amd64

variables:
  - name: CLUSTER_NAME
    description: "Name of the Kind cluster to create (for single cluster mode)"
    default: "airgap-cluster"
  - name: CLUSTER_COUNT
    description: "Number of clusters to provision (if > 1, provisions an interconnected multi-cluster mesh with non-conflicting ports)"
    default: "1"
  - name: BASE_API_PORT
    description: "Starting host port for Kube API servers"
    default: "6441"
  - name: BASE_HTTP_PORT
    description: "Starting host port for HTTP ingress"
    default: "8081"
  - name: BASE_HTTPS_PORT
    description: "Starting host port for HTTPS ingress"
    default: "8441"
```

---

## How to Build the Package

If you want to build the `.tar.zst` package from source:

```bash
cd packages/airgap-kind
zarf package create . --confirm --output ../../dist
```

---

## How to Deploy via Zarf

### Option 1: Deploy a Single Standalone Kind Cluster

```bash
zarf package deploy dist/zarf-package-airgap-kind-amd64-0.33.0.tar.zst --confirm
```

With custom cluster name:
```bash
zarf package deploy dist/zarf-package-airgap-kind-amd64-0.33.0.tar.zst \
  --set CLUSTER_NAME=my-airgap-cluster \
  --confirm
```

### Option 2: Deploy Multiple Interconnected Clusters (e.g., 3 clusters)

```bash
zarf package deploy dist/zarf-package-airgap-kind-amd64-0.33.0.tar.zst \
  --set CLUSTER_COUNT=3 \
  --confirm
```

This provisions `cluster-1`, `cluster-2`, and `cluster-3` with:
- Non-colliding API ports (`6441`, `6442`, `6443`)
- Non-colliding HTTP ingress (`8081`, `8082`, `8083`)
- Non-colliding HTTPS ingress (`8441`, `8442`, `8443`)
- Non-overlapping Pod subnets (`10.241.0.0/16`, `10.242.0.0/16`, `10.243.0.0/16`)
- Docker bridge static kernel routing between all nodes
- Cross-cluster CoreDNS mesh resolution (`*.mesh`)

---

## What to Do Next (Initialize Zarf)

Once the Kind cluster(s) are provisioned, your current kubecontext is set to the new cluster. You can immediately initialize Zarf using your existing local `zarf-init` package:

```bash
zarf init --confirm
```

If you deployed multiple clusters and want to initialize Zarf on `cluster-1`:
```bash
kubectl config use-context kind-cluster-1
zarf init --confirm
```

---

## Teardown via Zarf

To remove the deployed Kind cluster(s):
```bash
zarf package remove airgap-kind --confirm
```
