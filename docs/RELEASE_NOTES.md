# Airgap Kind & Zarf

Self-contained bundles for running Kind clusters and Zarf with no internet access.

### Artifacts
- `airgap-kind-zarf-linux-amd64.tar.gz`: Kind, kubectl, Zarf, node image and Zarf init package for Linux amd64
- `airgap-kind-zarf-windows-amd64.tar.gz`: the same for Windows amd64, with PowerShell, batch and Git Bash launchers
- `zarf-package-airgap-kind-amd64-0.33.0.tar.zst`: Zarf package that provisions Kind clusters on hosts that already have Docker and Zarf
- `SHA256SUMS.txt`: checksums for the artifacts above

### Versions
- Kind `v0.33.0`
- Kubernetes node image `kindest/node:v1.37.0`
- kubectl `v1.37.1`
- Zarf `v0.87.0` and Zarf init package `v0.87.0`

### Features
- One-command quickstart: load the node image, create a cluster and initialize Zarf (`./quickstart.sh`, `.\quickstart.ps1`).
- Up to 15 interconnected clusters with non-conflicting host ports and subnets, cross-cluster routes and `<cluster>.mesh` DNS (`multi-cluster up | test | down`).
- Provision clusters from an archive of Kind configs (`--archive configs.zip`).
