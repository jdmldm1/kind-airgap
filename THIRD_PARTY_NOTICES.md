# Third-Party Notices

Kind-Box's own scripts and configuration are licensed under the [MIT License](LICENSE). The release
bundles it builds contain the unmodified third-party software below, each under its own license. This
file does not change the license of Kind-Box's own files; follow the links for the exact terms.

## In the release bundles

| Component | Version | License | Source |
|---|---|---|---|
| [kind](https://github.com/kubernetes-sigs/kind) | v0.33.0 | Apache-2.0 | <https://github.com/kubernetes-sigs/kind/blob/main/LICENSE> |
| [kubectl](https://github.com/kubernetes/kubectl) | v1.37.4 | Apache-2.0 | <https://github.com/kubernetes/kubernetes/blob/master/LICENSE> |
| [Zarf](https://github.com/zarf-dev/zarf) CLI and init package | v0.87.0 | Apache-2.0 | <https://github.com/zarf-dev/zarf/blob/main/LICENSE> |
| kind node image (`kindest/node`) | v1.37.0 | Apache-2.0 for Kubernetes; Debian packages inside under their own licenses, including GPL and LGPL | <https://github.com/kubernetes-sigs/kind> |

The Zarf init package contains the container images Zarf needs in a cluster, such as its registry and
agent, each under its own license as listed by the Zarf project. Source for the Debian packages in the
node image is available from [Debian](https://sources.debian.org). Checksums for every downloaded file
are pinned in `deps.txt`.
