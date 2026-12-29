# Airgap Kind & Zarf (Windows amd64)

Everything needed to run Kind clusters and initialize Zarf on a host with no internet access.

| Component | Version |
|---|---|
| Kind CLI | `v0.33.0` |
| Kubernetes node image | `kindest/node:v1.37.0` |
| kubectl | `v1.37.4` |
| Zarf CLI | `v0.87.0` |
| Zarf init package | `v0.87.0` |

Requires Windows 10/11 or Server 2022+ (x86_64), Docker Desktop or Podman Desktop running, and Windows PowerShell 5.1 or PowerShell 7.

## Layout

```
bin\                    kind.exe, kubectl.exe, zarf.exe
images\                 kindest/node image archive
zarf-packages\          Zarf init package
configs\                kind-cluster.yaml (1 node, ports 80/443), kind-cluster-multi-node.yaml (1 + 2 workers)
scripts\                individual steps used by the launchers below
quickstart.ps1 / .bat   load image, create cluster, init Zarf
teardown.ps1 / .bat     delete a cluster
multi-cluster.ps1 / .bat  up | down | test for interconnected clusters
*.sh                    the same launchers for Git Bash
sha256sums.txt          checksums for every file
```

## Single cluster

```powershell
tar -xzf airgap-kind-zarf-windows-amd64.tar.gz
cd airgap-kind-zarf-windows-amd64

.\quickstart.ps1                                  # cluster "airgap-cluster" with Zarf
.\quickstart.ps1 -ClusterName dev -ConfigFile configs\kind-cluster-multi-node.yaml

$env:PATH = "$PWD\bin;$env:PATH"
kubectl get nodes
zarf tools get-creds

.\teardown.ps1                                    # or: .\teardown.ps1 -ClusterName dev
```

From `cmd.exe`, use `quickstart.bat` and `teardown.bat` with the same arguments.

## Multiple interconnected clusters

```powershell
.\multi-cluster.ps1 up                                        # c1, c2
.\multi-cluster.ps1 up -Clusters mgmt,workload-1,workload-2
.\multi-cluster.ps1 up -Count 3 -InitZarf first
.\multi-cluster.ps1 up -Archive .\my-kind-configs.zip         # .zip, .tar, .tar.gz, .tgz

.\multi-cluster.ps1 test                                      # cross-cluster checks, non-zero exit on failure
.\multi-cluster.ps1 down                                      # deletes the clusters created by "up"
.\multi-cluster.ps1 down -All                                 # deletes every Kind cluster on the host
```

Each cluster gets its own ports and subnets (up to 15 clusters):

| # | API | HTTP | HTTPS | NodePort | Pod subnet | Service subnet |
|---|---|---|---|---|---|---|
| 1 | 6441 | 8081 | 8441 | 30100 | 10.241.0.0/16 | 10.91.0.0/16 |
| 2 | 6442 | 8082 | 8442 | 30200 | 10.242.0.0/16 | 10.92.0.0/16 |
| N | 6440+N | 8080+N | 8440+N | 30000+100N | 10.(240+N).0.0/16 | 10.(90+N).0.0/16 |

Change the starting ports with `-BaseApiPort`, `-BaseHttpPort` and `-BaseHttpsPort`.

How the clusters reach each other:

- Static routes on every node send other clusters' pod and service subnets to that cluster's node over the shared `kind` Docker network.
- CoreDNS in every cluster resolves `<cluster>.mesh` to that cluster's node, e.g. `http://mgmt.mesh:30100`.
- From the host, each cluster is at `127.0.0.1:<API port>`, `http://localhost:<HTTP port>` and `https://localhost:<HTTPS port>`.

Configs from `-Archive` keep their own node layout; a name, non-conflicting networking and the bundled node image are added when missing. The topology is written to `configs\generated\topology.txt`.
