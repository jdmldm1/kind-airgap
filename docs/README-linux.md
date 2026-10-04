# Airgap Kind & Zarf Offline Distribution (Linux amd64)

This package contains everything required to bootstrap single or multi-cluster Kubernetes environments with **Kind** and initialize **Zarf** in an isolated, air-gapped environment without any internet access.

## Included Components & Versions

| Component | Version | Architecture | Description |
|---|---|---|---|
| **Kind CLI** | `v0.33.0` | `linux/amd64` | Kubernetes in Docker node manager CLI |
| **Kubernetes Node Image** | `v1.37.0` | `linux/amd64` | `kindest/node:v1.37.0` preloaded image tarball |
| **Kubectl CLI** | `v1.37.1` | `linux/amd64` | Official Kubernetes control CLI |
| **Zarf CLI** | `v0.87.0` | `linux/amd64` | Airgap Kubernetes packaging & delivery tool |
| **Zarf Init Package** | `v0.87.0` | `amd64` | Complete offline bundle with Zarf registry, agent, injector |

## Directory Layout

```
.
├── bin/
│   ├── kind                     # Kind binary
│   ├── zarf                     # Zarf binary
│   └── kubectl                  # Kubectl binary
├── images/
│   └── kindest-node-v1.37.0.tar # Exported node container image (Kubernetes v1.37.0)
├── zarf-packages/
│   └── zarf-init-amd64-v0.87.0.tar.zst # Zarf init package
├── configs/
│   ├── kind-cluster.yaml        # Single-node cluster config (ports 80 & 443 forwarded)
│   └── kind-cluster-multi-node.yaml # 3-node HA cluster config (1 CP + 2 Workers)
├── scripts/
│   ├── 01-load-images.sh        # Loads node image into Docker or Podman
│   ├── 02-create-cluster.sh     # Provisions a single Kind cluster
│   ├── 03-init-zarf.sh          # Initializes Zarf into the active cluster
│   ├── quickstart.sh            # Runs 01, 02, and 03 in one go
│   ├── teardown.sh              # Deletes a single cluster
│   ├── multi-cluster-up.sh      # Provisions 1-to-N interconnected clusters with exposed ports
│   ├── multi-cluster-down.sh    # Tears down multi-cluster environments
│   └── multi-cluster-test.sh    # Verifies cross-cluster DNS & connectivity
├── quickstart.sh                # Root convenience single-cluster bootstrap
├── teardown.sh                  # Root convenience teardown script
├── multi-cluster.sh             # Root multi-cluster CLI (up | down | test)
└── sha256sums.txt               # Verification checksums for all files
```

## Prerequisites

On the target airgap host:
1. Linux x86_64 (`linux/amd64`).
2. **Docker** (`docker >= 20.10`) or **Podman** (`podman >= 4.0`) installed and running.

---

## 🚀 Multi-Cluster Provisioning & Interconnect (One-to-Many)

To rapidly spin up multiple interconnected clusters that can communicate with each other and have dedicated exposed ports:

### 1. Provision 1-to-N Clusters

You can specify cluster names or a count:

```bash
# Provision clusters from an archive (.zip, .tar, .tar.gz, .tgz) of Kind YAML configs:
./multi-cluster.sh up --archive ./my-kind-configs.zip

# Provision named clusters (e.g. mgmt and two workload clusters):
./multi-cluster.sh up --clusters mgmt,workload-1,workload-2

# Or provision by count:
./multi-cluster.sh up --count 3

# With automated Zarf initialization on the primary hub cluster:
./multi-cluster.sh up --clusters mgmt,workload-1 --init-zarf first
```

### Deterministic Port & Subnet Matrix

The multi-cluster orchestrator automatically prevents port collisions and subnet overlaps:

| Cluster Index | Cluster Name | Kube API Port | Ingress HTTP | Ingress HTTPS | NodePort Slice | Pod Subnet | Service Subnet |
|---|---|---|---|---|---|---|---|
| **1** | `c1` / `mgmt` | `6441` | `8081` | `8441` | `30100` | `10.241.0.0/16` | `10.91.0.0/16` |
| **2** | `c2` / `workload-1` | `6442` | `8082` | `8442` | `30200` | `10.242.0.0/16` | `10.92.0.0/16` |
| **3** | `c3` / `workload-2` | `6443` | `8083` | `8443` | `30300` | `10.243.0.0/16` | `10.93.0.0/16` |
| **$N$** | `cluster-$N$` | `6440+N` | `8080+N` | `8440+N` | `30000+100*N` | `10.240+N.0.0/16`| `10.90+N.0.0/16`|

### How Cross-Cluster Communication Works

1. **Docker Shared Bridge Network**: All Kind nodes run on the unified `kind` bridge network. Container names (e.g., `mgmt-control-plane`) resolve natively inside Docker.
2. **Inter-Cluster Kernel Routing**: Static routes are automatically injected into each node's network namespace (`ip route add <dst-pod-net> via <dst-node-ip> dev eth0`). Pods in one cluster can route directly to Pods or Services in another cluster without NAT.
3. **CoreDNS Cross-Cluster Mesh (`*.mesh`)**: CoreDNS on each cluster is configured with a mesh hosts block. Pods in any cluster can resolve other clusters by name:
   - `http://mgmt.mesh:80`
   - `http://workload-1.mesh:30200`
4. **Host Port Forwarding**: The host workstation can directly access any cluster's API (`127.0.0.1:644x`), HTTP Ingress (`http://localhost:808x`), or HTTPS Ingress (`https://localhost:844x`).

### 2. Test Cross-Cluster Connectivity

```bash
./multi-cluster.sh test
```

### 3. Switch Between Clusters

```bash
kubectl config use-context kind-mgmt
kubectl config use-context kind-workload-1
```

### 4. Tear Down Multi-Cluster Environment

```bash
./multi-cluster.sh down
```

---

## 🛠 Single Cluster Bootstrap

For a single standalone cluster:

```bash
# 1. Run single-cluster quickstart
./quickstart.sh

# 2. Add binaries to current shell PATH
export PATH="$(pwd)/bin:$PATH"

# 3. Verify
kubectl get nodes -o wide
zarf package list

# 4. Cleanup
./teardown.sh
```

---

## Interacting with Zarf in Airgap

- **Inspect Zarf Service Credentials**:
  ```bash
  zarf tools get-creds
  ```
- **Access Zarf Registry**:
  ```bash
  zarf connect registry
  ```
- **Deploy Offline Zarf Packages**:
  ```bash
  zarf package deploy ./my-package-amd64.tar.zst --confirm
  ```