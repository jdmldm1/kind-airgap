# Airgap Kind & Zarf (Linux amd64)

Everything needed to run Kind clusters and initialize Zarf on a host with no internet access.

| Component | Version |
|---|---|
| Kind CLI | `v0.33.0` |
| Kubernetes node image | `kindest/node:v1.37.0` |
| kubectl | `v1.37.1` |
| Zarf CLI | `v0.87.0` |
| Zarf init package | `v0.87.0` |

Requires Linux x86_64 with Docker (20.10+) or Podman (4.0+) running.

## Layout

```
bin/                    kind, kubectl, zarf
images/                 kindest/node image archive
zarf-packages/          Zarf init package
configs/                kind-cluster.yaml (1 node, ports 80/443), kind-cluster-multi-node.yaml (1 + 2 workers)
scripts/                individual steps used by the launchers below
quickstart.sh           load image, create cluster, init Zarf
teardown.sh             delete a cluster
multi-cluster.sh        up | down | test for interconnected clusters
sha256sums.txt          checksums for every file (sha256sum -c sha256sums.txt)
```

## Single cluster

```bash
tar -xzf airgap-kind-zarf-linux-amd64.tar.gz
cd airgap-kind-zarf-linux-amd64

./quickstart.sh                                   # cluster "airgap-cluster" with Zarf
./quickstart.sh dev configs/kind-cluster-multi-node.yaml

export PATH="$PWD/bin:$PATH"
kubectl get nodes
zarf tools get-creds

./teardown.sh                                     # or: ./teardown.sh dev
```

Run the steps separately with `scripts/01-load-images.sh`, `scripts/02-create-cluster.sh [name] [config]` and `scripts/03-init-zarf.sh`.

## Multiple interconnected clusters

```bash
./multi-cluster.sh up                                         # c1, c2
./multi-cluster.sh up --clusters mgmt,workload-1,workload-2
./multi-cluster.sh up --count 3 --init-zarf first
./multi-cluster.sh up --archive ./my-kind-configs.zip         # .zip, .tar, .tar.gz, .tgz

./multi-cluster.sh test                                       # cross-cluster checks, non-zero exit on failure
./multi-cluster.sh down                                       # deletes the clusters created by "up"
./multi-cluster.sh down --all                                 # deletes every Kind cluster on the host
```

Each cluster gets its own ports and subnets (up to 15 clusters):

| # | API | HTTP | HTTPS | NodePort | Pod subnet | Service subnet |
|---|---|---|---|---|---|---|
| 1 | 6441 | 8081 | 8441 | 30100 | 10.241.0.0/16 | 10.91.0.0/16 |
| 2 | 6442 | 8082 | 8442 | 30200 | 10.242.0.0/16 | 10.92.0.0/16 |
| N | 6440+N | 8080+N | 8440+N | 30000+100N | 10.(240+N).0.0/16 | 10.(90+N).0.0/16 |

Change the starting ports with `--base-api`, `--base-http` and `--base-https`.

How the clusters reach each other:

- Static routes on every node send other clusters' pod and service subnets to that cluster's node over the shared `kind` Docker network.
- CoreDNS in every cluster resolves `<cluster>.mesh` to that cluster's node, e.g. `http://mgmt.mesh:30100`.
- From the host, each cluster is at `127.0.0.1:<API port>`, `http://localhost:<HTTP port>` and `https://localhost:<HTTPS port>`.

Configs from `--archive` keep their own node layout; a name, non-conflicting networking and the bundled node image are added when missing. The topology is written to `configs/generated/topology.txt`.
