
airgap packages for bootstrapping Kubernetes environments with **Kind** and **Zarf**.


| Archive | Target Host OS | Target Arch | File Size | SHA256 Checksum |
|---|---|---|---|---|
| [`airgap-kind-zarf-linux-amd64.tar.gz`](../../releases) | Linux | `amd64` (x86_64) | ~841 MB | `cdcd5bbaf3ff5a1ac4bdb0849aaf8bfeef13769b9243d93242fdcb230c86381a` |
| [`airgap-kind-zarf-windows-amd64.tar.gz`](../../releases) | Windows | `amd64` (x86_64) | ~842 MB | `0dfe10dd29f74f530b56f046d9fd9a704005de82409d8e3180f5ea588b51f125` |
| [`zarf-package-airgap-kind-amd64-0.33.0.tar.zst`](../../releases) | Linux & Windows | `amd64` | ~411 MB | `f3b2618f72b2f729623ad6187d15b0b356d061f94870ab077ecc3b244a223590` |

---

## Whats included

| Component | Version | Description |
|---|---|---|
| **Kind CLI** | `v0.33.0` | CLI to manage local Kubernetes clusters inside container runtimes |
| **Kubernetes Node Image** | `v1.37.0` | `kindest/node:v1.37.0` container image tarball with control plane, etcd, CNI, storage |
| **Kubectl CLI** | `v1.37.1` | Kubernetes control CLI |
| **Zarf CLI** | `v0.87.0` | Airgap packaging, deployment, and delivery engine |
| **Zarf Init Package** | `v0.87.0` | Complete offline package containing Zarf injector, internal Docker registry, and agent |


### Usage: Linux

```bash
tar -xzf airgap-kind-zarf-linux-amd64.tar.gz
cd airgap-kind-zarf-linux-amd64

# provision from an archive of Kind YAML configs (.zip, .tar, .tar.gz, .tgz):
./multi-cluster.sh up --archive ./my-kind-configs.zip

# Or spin up named clusters (e.g. mgmt and two workloads):
./multi-cluster.sh up --clusters mgmt,workload-1,workload-2

# Or spin up by count with Zarf initialized on the first cluster (hub registry):
./multi-cluster.sh up --count 3 --init-zarf first

# Teardown all clusters (or by archive: ./multi-cluster.sh down --archive ./my-kind-configs.zip):
./multi-cluster.sh down
```

### Usage: Windows (PowerShell / CMD)

```powershell
tar -xzf airgap-kind-zarf-windows-amd64.tar.gz
cd airgap-kind-zarf-windows-amd64

# provision from an archive of Kind YAML configs (.zip, .tar, .tar.gz, .tgz):
.\multi-cluster.ps1 up -Archive .\my-kind-configs.zip

# Or spin up named clusters in PowerShell:
.\multi-cluster.ps1 up -Clusters @("mgmt", "workload-1", "workload-2")

# Or spin up by count with Zarf initialized on the primary cluster:
.\multi-cluster.ps1 up -Count 3 -InitZarf first

# Teardown all clusters (or by archive: .\multi-cluster.ps1 down -Archive .\my-kind-configs.zip):
.\multi-cluster.ps1 down
```

### Usage: Standalone Zarf Package Deployment for environments already with Docker, Zarf, and `zarf-init`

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

