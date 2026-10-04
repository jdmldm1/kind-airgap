# Airgap Kind & Zarf Offline Release

This release provides self-contained, airgap-ready distributions for deploying and interconnecting Kubernetes in Docker (Kind) clusters with Defense Unicorns Zarf in strictly offline / air-gapped environments.

### Included Distribution Archives
- **`airgap-kind-zarf-linux-amd64.tar.gz`** (~841 MB) — Full offline Kind + Zarf + Zarf init bundle for Linux amd64
- **`airgap-kind-zarf-windows-amd64.tar.gz`** (~842 MB) — Full offline Kind + Zarf + Zarf init bundle for Windows amd64
- **`zarf-package-airgap-kind-amd64-0.33.0.tar.zst`** (~411 MB) — Standalone Zarf package (for hosts with existing Docker & Zarf)
- **`SHA256SUMS.txt`** — SHA256 checksum manifest for all release artifacts

### Bundled Components & Versions
- **Kind CLI**: `v0.33.0`
- **Kubernetes Node Image**: `kindest/node:v1.37.0` (Kubernetes `v1.37.0`)
- **Kubectl CLI**: `v1.37.1`
- **Zarf CLI**: `v0.87.0`
- **Zarf Init Package**: `zarf-init-amd64-v0.87.0.tar.zst`

### Key Features
- 🚀 **1-Command Offline Quickstart**: Preloaded images, binaries, and automatic Zarf initialization (`./quickstart.sh` or `.\quickstart.ps1`).
- 🌐 **Multi-Cluster Orchestration (1-to-15+)**: Provisions multiple interconnected Kind clusters with non-conflicting host ports (Kube API, HTTP, HTTPS), direct Docker bridge routing, and CoreDNS cross-cluster resolution (`<service>.<namespace>.<cluster-name>.mesh`).
- 📦 **Config Bundle Auto-Provisioning**: Ingests `.zip` or `.tar.gz` archives of Kind configs and automatically bootstraps and meshes all clusters defined within (`--archive configs.zip`).
- 🛡️ **Zero Outbound Access Required**: 100% air-gap tested and compliant.
