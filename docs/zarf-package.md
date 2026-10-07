# airgap-kind Zarf package

`zarf-package-airgap-kind-amd64-0.33.0.tar.zst` provisions Kind clusters through a standard Zarf deploy. It contains Kind, kubectl and the node image for Linux and Windows, but not Zarf or the Zarf init package: use it on hosts that already have Docker (or Podman) and the Zarf CLI.

## Variables

| Variable | Default | Purpose |
|---|---|---|
| `CLUSTER_NAME` | `airgap-cluster` | Cluster name in single-cluster mode |
| `CLUSTER_COUNT` | `1` | Above 1, provisions `cluster-1`..`cluster-N` as an interconnected mesh |
| `BASE_API_PORT` | `6441` | First API server host port (multi-cluster) |
| `BASE_HTTP_PORT` | `8081` | First HTTP host port (multi-cluster) |
| `BASE_HTTPS_PORT` | `8441` | First HTTPS host port (multi-cluster) |
| `CONFIGS_ARCHIVE` | | Archive of Kind configs to provision instead |

## Deploy

Files are extracted to `./kind-env` in the current directory, then the cluster(s) are created.

```bash
zarf package deploy zarf-package-airgap-kind-amd64-0.33.0.tar.zst --confirm
zarf package deploy zarf-package-airgap-kind-amd64-0.33.0.tar.zst --set CLUSTER_NAME=dev --confirm
zarf package deploy zarf-package-airgap-kind-amd64-0.33.0.tar.zst --set CLUSTER_COUNT=3 --confirm
```

The single-cluster mode uses `kind-env/configs/kind-cluster.yaml`, which binds host ports 80 and 443. Multi-cluster mode uses the port and subnet scheme described in the bundle READMEs.

Then initialize Zarf with your own init package:

```bash
kubectl config use-context kind-airgap-cluster    # or kind-cluster-1, ...
zarf init --confirm
```

## Remove

Run from the same directory as the deploy:

```bash
zarf package remove zarf-package-airgap-kind-amd64-0.33.0.tar.zst --confirm
```

This deletes the clusters the deploy created, which are recorded in `kind-env/configs/generated/`.
