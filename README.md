# Airgap Kind & Zarf Bundles (Single & Multi-Cluster Mesh)

Standalone, production-grade airgap distribution archives for bootstrapping local single-cluster and multi-cluster Kubernetes environments with **Kind** and deploying **Zarf** offline.

## Generated Archives

Location: `dist/`

| Archive | Target Host OS | Target Arch | File Size | SHA256 Checksum |
|---|---|---|---|---|
| [`airgap-kind-zarf-linux-amd64.tar.gz`](../../releases) | Linux | `amd64` (x86_64) | ~841 MB | `cdcd5bbaf3ff5a1ac4bdb0849aaf8bfeef13769b9243d93242fdcb230c86381a` |
| [`airgap-kind-zarf-windows-amd64.tar.gz`](../../releases) | Windows | `amd64` (x86_64) | ~842 MB | `0dfe10dd29f74f530b56f046d9fd9a704005de82409d8e3180f5ea588b51f125` |
| [`zarf-package-airgap-kind-amd64-0.33.0.tar.zst`](../../releases) | Linux & Windows | `amd64` | ~411 MB | `f3b2618f72b2f729623ad6187d15b0b356d061f94870ab077ecc3b244a223590` |

*Checksum manifest: [`SHA256SUMS.txt`](SHA256SUMS.txt)*

> [!NOTE]
> Prebuilt offline archives are published directly to [GitHub Releases](../../releases). To build the archives locally or in CI, run `./scripts/build-ci.sh` (or trigger the GitHub Actions release pipeline).

> [!TIP]
> **Already have Docker, Zarf, and `zarf-init` in place?**
> Use the standalone Zarf package `zarf-package-airgap-kind-amd64-0.33.0.tar.zst` (or build from [`packages/airgap-kind/zarf.yaml`](packages/airgap-kind/zarf.yaml)). It omits the ~450 MB Zarf CLI and init packages and focuses strictly on rapidly deploying single or multi-cluster Kind environments.

---

## Included Component Versions

Each archive contains matched, tested, and verified dependencies:

| Component | Version | Description |
|---|---|---|
| **Kind CLI** | `v0.33.0` | CLI to manage local Kubernetes clusters inside container runtimes |
| **Kubernetes Node Image** | `v1.37.0` | `kindest/node:v1.37.0` container image tarball with control plane, etcd, CNI, storage |
| **Kubectl CLI** | `v1.37.1` | Kubernetes control CLI |
| **Zarf CLI** | `v0.87.0` | Airgap packaging, deployment, and delivery engine |
| **Zarf Init Package** | `v0.87.0` | Complete offline package containing Zarf injector, internal Docker registry, and agent |

---

## 🚀 One-to-Many Multi-Cluster Mesh Provisioner

Each package includes a built-in orchestrator that provisions $N$ clusters with:
- **Zero Port Collisions**: Automatically calculates distinct host ports for API servers, Ingress HTTP, HTTPS, and NodePorts.
- **Non-Overlapping CIDRs**: Generates unique Pod subnets (`10.241.0.0/16`, `10.242.0.0/16`...) and Service subnets (`10.91.0.0/16`, `10.92.0.0/16`...).
- **Inter-Cluster Kernel Routing**: Injects direct kernel routes into all node containers so Pods in any cluster can route directly to Pods or Services in any other cluster over the Docker bridge without NAT.
- **Mesh DNS Discovery (`*.mesh`)**: Automatically configures CoreDNS on all clusters with cross-cluster host mapping (e.g. `http://mgmt.mesh:80`, `http://workload-1.mesh:30200`).
- **Host Port Forwarding**: Exposes HTTP/HTTPS ingress and API servers to the host workstation at `127.0.0.1:<port>`.

### Port & Subnet Matrix

| Cluster Index | Example Name | Kube API Port | Ingress HTTP | Ingress HTTPS | NodePort Slice | Pod Subnet | Service Subnet |
|---|---|---|---|---|---|---|---|
| **1** | `mgmt` / `c1` | `6441` | `8081` | `8441` | `30100` | `10.241.0.0/16` | `10.91.0.0/16` |
| **2** | `workload-1` / `c2` | `6442` | `8082` | `8442` | `30200` | `10.242.0.0/16` | `10.92.0.0/16` |
| **3** | `workload-2` / `c3` | `6443` | `8083` | `8443` | `30300` | `10.243.0.0/16` | `10.93.0.0/16` |
| **$N$** | `cluster-$N$` | `6440+N` | `8080+N` | `8440+N` | `30000+100*N` | `10.240+N.0.0/16`| `10.90+N.0.0/16`|

### Usage: Linux

```bash
tar -xzf airgap-kind-zarf-linux-amd64.tar.gz
cd airgap-kind-zarf-linux-amd64

# Auto-provision from an archive of Kind YAML configs (.zip, .tar, .tar.gz, .tgz):
./multi-cluster.sh up --archive ./my-kind-configs.zip

# Or spin up named clusters (e.g. mgmt and two workloads):
./multi-cluster.sh up --clusters mgmt,workload-1,workload-2

# Or spin up by count with Zarf initialized on the first cluster (hub registry):
./multi-cluster.sh up --count 3 --init-zarf first

# Run automated cross-cluster connectivity tests:
./multi-cluster.sh test

# Teardown all clusters (or by archive: ./multi-cluster.sh down --archive ./my-kind-configs.zip):
./multi-cluster.sh down
```

### Usage: Windows (PowerShell / CMD)

```powershell
tar -xzf airgap-kind-zarf-windows-amd64.tar.gz
cd airgap-kind-zarf-windows-amd64

# Auto-provision from an archive of Kind YAML configs (.zip, .tar, .tar.gz, .tgz):
.\multi-cluster.ps1 up -Archive .\my-kind-configs.zip

# Or spin up named clusters in PowerShell:
.\multi-cluster.ps1 up -Clusters @("mgmt", "workload-1", "workload-2")

# Or spin up by count with Zarf initialized on the primary cluster:
.\multi-cluster.ps1 up -Count 3 -InitZarf first

# Run automated cross-cluster connectivity tests:
.\multi-cluster.ps1 test

# Teardown all clusters (or by archive: .\multi-cluster.ps1 down -Archive .\my-kind-configs.zip):
.\multi-cluster.ps1 down
```
*(In Command Prompt: `multi-cluster.bat up -Archive my-configs.zip`)*

---

## 🛠 Single Cluster Bootstrap

For running a single cluster:
- **Linux**: `./quickstart.sh` (cleanup with `./teardown.sh`)
- **Windows**: `.\quickstart.ps1` or `quickstart.bat` (cleanup with `.\teardown.ps1`)

---

## 📦 Standalone Zarf Package Deployment (`zarf.yaml`)

For environments with Docker, Zarf CLI, and `zarf-init` already present:

### Deploying the Pre-Built Package:
```bash
# 1. Deploy 1 cluster
zarf package deploy dist/zarf-package-airgap-kind-amd64-0.33.0.tar.zst --confirm

# 2. Or deploy N interconnected clusters (e.g., 3 clusters)
zarf package deploy dist/zarf-package-airgap-kind-amd64-0.33.0.tar.zst \
  --set CLUSTER_COUNT=3 \
  --confirm

# 3. Immediately init Zarf into the active cluster with your existing init package:
zarf init --confirm
```

### Building from Source:
```bash
cd packages/airgap-kind
zarf package create . --confirm --output ../../dist
```

