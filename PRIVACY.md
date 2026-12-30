# Privacy

Kind-Box builds offline bundles for running kind clusters and Zarf with no internet access. It has no
account, telemetry or analytics and sends nothing to the developer.

- **Building** a bundle (`build.sh` / `build.ps1`) downloads kind, kubectl, Zarf, the Zarf init
  package and the kind node image from their official sources (GitHub, dl.k8s.io and Docker Hub), which
  see the build machine's IP address under their own privacy policies.
- **Using** a bundle needs no network. Clusters, images and everything deployed into them stay on the
  machine running Docker until you tear them down.
