#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="${ROOT}/bundle"
DOWNLOADS="${ROOT}/downloads"
BUILD="${ROOT}/build"
DIST="${ROOT}/dist"

NODE_IMAGE="kindest/node:v1.37.0"
NODE_IMAGE_DIGEST="sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5"
NODE_TAR="${DOWNLOADS}/kindest-node-v1.37.0.tar"
ZARF_INIT="zarf-init-amd64-v0.87.0.tar.zst"

echo "== Downloading dependencies"
mkdir -p "${DOWNLOADS}"
while read -r file sha url; do
  [[ -z "${file}" || "${file}" == \#* ]] && continue
  dest="${DOWNLOADS}/${file}"
  if [[ -f "${dest}" ]] && echo "${sha}  ${dest}" | sha256sum -c --quiet - 2>/dev/null; then
    continue
  fi
  echo "${file}"
  curl -fsSL --retry 5 --retry-delay 2 -o "${dest}" "${url}"
  echo "${sha}  ${dest}" | sha256sum -c --quiet - || {
    echo "Checksum mismatch: ${file}" >&2; exit 1
  }
done < <(tr -d '\r' <"${ROOT}/deps.txt")

if [[ ! -f "${NODE_TAR}" ]]; then
  echo "== Exporting ${NODE_IMAGE}"
  docker pull --platform linux/amd64 "${NODE_IMAGE}@${NODE_IMAGE_DIGEST}"
  docker tag "${NODE_IMAGE}@${NODE_IMAGE_DIGEST}" "${NODE_IMAGE}"
  docker save -o "${NODE_TAR}" "${NODE_IMAGE}"
fi

echo "== Assembling bundles"
rm -rf "${BUILD}" "${DIST}"
mkdir -p "${DIST}"

assemble() {
  local os="$1" ext="$2" dir="${BUILD}/airgap-kind-zarf-$1-amd64"
  mkdir -p "${dir}/bin" "${dir}/images" "${dir}/zarf-packages"
  cp -R "${SRC}/configs" "${SRC}/scripts" "${dir}/"
  cp "${SRC}"/*.sh "${dir}/"
  cp "${NODE_TAR}" "${dir}/images/"
  cp "${DOWNLOADS}/${ZARF_INIT}" "${dir}/zarf-packages/"
  for tool in kind kubectl zarf; do
    cp "${DOWNLOADS}/${tool}-${os}-amd64${ext}" "${dir}/bin/${tool}${ext}"
  done
  cp "${ROOT}/docs/README-${os}.md" "${dir}/README.md"
  if [[ "${os}" == windows ]]; then
    cp "${SRC}"/*.ps1 "${SRC}"/*.bat "${dir}/"
  else
    rm "${dir}/scripts/"*.ps1
  fi
  chmod 755 "${dir}"/bin/* "${dir}"/*.sh "${dir}"/scripts/*.sh
  (cd "${dir}" && find . -type f ! -name sha256sums.txt | sort | sed 's|^\./||' | xargs sha256sum >sha256sums.txt)
  tar -C "${BUILD}" --owner=0 --group=0 --mode=go-w -czf "${DIST}/$(basename "${dir}").tar.gz" "$(basename "${dir}")"
}
assemble linux ""
assemble windows ".exe"

echo "== Building Zarf package"
STAGE="${BUILD}/zarf-package"
mkdir -p "${STAGE}/bin" "${STAGE}/images"
cp -R "${SRC}/zarf.yaml" "${SRC}/configs" "${SRC}/scripts" "${STAGE}/"
cp "${NODE_TAR}" "${STAGE}/images/"
for tool in kind kubectl; do
  cp "${DOWNLOADS}/${tool}-linux-amd64" "${STAGE}/bin/${tool}"
  cp "${DOWNLOADS}/${tool}-windows-amd64.exe" "${STAGE}/bin/${tool}.exe"
done
chmod 755 "${DOWNLOADS}/zarf-linux-amd64"
"${DOWNLOADS}/zarf-linux-amd64" package create "${STAGE}" --confirm --output "${DIST}"

(cd "${DIST}" && find . -maxdepth 1 -type f ! -name SHA256SUMS.txt | sort | sed 's|^\./||' | xargs sha256sum >SHA256SUMS.txt)
echo "== Done"
cat "${DIST}/SHA256SUMS.txt"
