# kind-airgap

Airgap bundles for running [Kind](https://kind.sigs.k8s.io/) clusters and [Zarf](https://zarf.dev/) with no internet access.

| Release artifact | Use it when |
|---|---|
| `airgap-kind-zarf-linux-amd64.tar.gz` | Linux host: Kind, kubectl, Zarf, node image and Zarf init package |
| `airgap-kind-zarf-windows-amd64.tar.gz` | Windows host: the same, with PowerShell and batch launchers |
| `zarf-package-airgap-kind-amd64-0.33.0.tar.zst` | Host that already has Docker and Zarf: deploy Kind clusters as a Zarf package |
| `SHA256SUMS.txt` | Checksums for the artifacts above |

Bundled versions: Kind `v0.33.0`, Kubernetes node `v1.37.0`, kubectl `v1.37.4`, Zarf `v0.87.0`.

## Quick start

Linux:

```bash
tar -xzf airgap-kind-zarf-linux-amd64.tar.gz && cd airgap-kind-zarf-linux-amd64
./quickstart.sh                              # one cluster with Zarf initialized
./multi-cluster.sh up --count 3              # or several interconnected clusters
```

Windows:

```powershell
tar -xzf airgap-kind-zarf-windows-amd64.tar.gz; cd airgap-kind-zarf-windows-amd64
.\quickstart.ps1
.\multi-cluster.ps1 up -Count 3
```

Zarf package:

```bash
zarf package deploy zarf-package-airgap-kind-amd64-0.33.0.tar.zst --set CLUSTER_COUNT=3 --confirm
```

Full usage: [Linux bundle](docs/README-linux.md), [Windows bundle](docs/README-windows.md), [Zarf package](docs/zarf-package.md).

## Repository layout

```
bundle/          source for the bundles and the Zarf package (scripts, configs, launchers, zarf.yaml)
docs/            READMEs shipped inside each bundle, Zarf package docs, release notes
tests/           end-to-end tests against built artifacts
deps.txt         pinned download URLs and SHA256 checksums
build.sh         build on Linux, WSL or CI
build.ps1        build on Windows
```

## Building

Requires Docker (to export the node image) and network access. Artifacts are written to `dist/`.

```bash
./build.sh                                   # Linux / WSL
```

```powershell
.\build.ps1                                  # Windows
```

## Testing

The end-to-end tests extract the built bundle into a temp directory and exercise the quickstart, multi-cluster (from an archive of configs) and Zarf package paths, deleting every cluster they create. They bind host ports 80/443 and 7441+, so stop anything using those first.

```bash
./tests/e2e.sh                               # Linux / WSL
```

```powershell
.\tests\e2e.ps1                              # Windows
```

Releases are built and published by `.github/workflows/release.yml` on `v*` tags.
