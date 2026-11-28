#!/usr/bin/env bash
# Build local release tarball for OpenTurath Manuskrip (TIDAK mengunggah/deploy otomatis).
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_ROOT="$(cd "${ROOT_DIR}/../.." && pwd)"
VERSION="${1:-2.0.0-$(date -u +%Y%m%d%H%M)}"
DIST_DIR="${REPO_ROOT}/ecosystem/dist"
PKG_NAME="openturath-manuskrip-${VERSION}"
STAGE="$(mktemp -d)"

trap 'rm -rf "${STAGE}"' EXIT
mkdir -p "${DIST_DIR}" "${STAGE}/${PKG_NAME}"

cp -R "${ROOT_DIR}/app" "${ROOT_DIR}/worker" "${ROOT_DIR}/cron" "${ROOT_DIR}/assets" "${ROOT_DIR}/deploy" "${ROOT_DIR}/pyproject.toml" "${ROOT_DIR}/.env.example" "${STAGE}/${PKG_NAME}/"
mkdir -p "${STAGE}/${PKG_NAME}/web"
cp -R "${REPO_ROOT}/website/manuskrip/"* "${STAGE}/${PKG_NAME}/web/"
rm -f "${STAGE}/${PKG_NAME}/web/PLAN.md" "${STAGE}/${PKG_NAME}/web/UJI_AWAL_TEMUAN.md"

tar -C "${STAGE}" -czf "${DIST_DIR}/${PKG_NAME}.tar.gz" "${PKG_NAME}"
shasum -a 256 "${DIST_DIR}/${PKG_NAME}.tar.gz" > "${DIST_DIR}/${PKG_NAME}.tar.gz.sha256"
echo "Release tarball built: ${DIST_DIR}/${PKG_NAME}.tar.gz"
