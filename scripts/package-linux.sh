#!/usr/bin/env bash
set -euo pipefail

# Builds and packages Wordsmith for Linux (`wordsmith-linux` + .desktop + config).
# Produces:
#   dist/wordsmith-linux-x86_64.tar.gz (or host arch)
#   dist/wordsmith_<version>_<arch>.deb (when dpkg-deb is installed)

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="${VERSION:-0.1.0}"
ARCH="$(uname -m)"
PKG_DIR="${ROOT}/dist/linux-${ARCH}"

echo "1/3 Building wordsmith-linux (release)..."
cargo build --release -p wtw-linux --manifest-path "${ROOT}/Cargo.toml"

echo "2/3 Staging bundle in ${PKG_DIR}..."
rm -rf "${PKG_DIR}"
mkdir -p "${PKG_DIR}/bin" "${PKG_DIR}/share/applications" \
  "${PKG_DIR}/share/icons/hicolor/256x256/apps" \
  "${PKG_DIR}/share/icons/hicolor/512x512/apps" \
  "${PKG_DIR}/config"
cp "${ROOT}/target/release/wordsmith-linux" "${PKG_DIR}/bin/wordsmith-linux"
chmod +x "${PKG_DIR}/bin/wordsmith-linux"
cp "${ROOT}/apps/linux/packaging/wordsmith.desktop" "${PKG_DIR}/share/applications/wordsmith.desktop"
cp "${ROOT}/apps/linux/packaging/wordsmith.png" "${PKG_DIR}/share/icons/hicolor/256x256/apps/wordsmith.png"
cp "${ROOT}/apps/linux/packaging/wordsmith-512.png" "${PKG_DIR}/share/icons/hicolor/512x512/apps/wordsmith.png"
cp "${ROOT}/apps/linux/config/linux.toml" "${PKG_DIR}/config/linux.toml"

TARBALL="${ROOT}/dist/wordsmith-linux-${ARCH}.tar.gz"
tar -czf "${TARBALL}" -C "${ROOT}/dist" "linux-${ARCH}"
echo "Packaged ${TARBALL}"

echo "3/3 Checking dpkg-deb..."
if command -v dpkg-deb >/dev/null 2>&1; then
  DEB_ARCH="$(dpkg --print-architecture 2>/dev/null || echo amd64)"
  DEB_ROOT="${ROOT}/dist/deb-${DEB_ARCH}"
  rm -rf "${DEB_ROOT}"
  mkdir -p "${DEB_ROOT}/DEBIAN" "${DEB_ROOT}/usr/bin" \
    "${DEB_ROOT}/usr/share/applications" \
    "${DEB_ROOT}/usr/share/icons/hicolor/256x256/apps" \
    "${DEB_ROOT}/usr/share/icons/hicolor/512x512/apps"
  cp "${PKG_DIR}/bin/wordsmith-linux" "${DEB_ROOT}/usr/bin/wordsmith-linux"
  cp "${PKG_DIR}/share/applications/wordsmith.desktop" "${DEB_ROOT}/usr/share/applications/wordsmith.desktop"
  cp "${ROOT}/apps/linux/packaging/wordsmith.png" "${DEB_ROOT}/usr/share/icons/hicolor/256x256/apps/wordsmith.png"
  cp "${ROOT}/apps/linux/packaging/wordsmith-512.png" "${DEB_ROOT}/usr/share/icons/hicolor/512x512/apps/wordsmith.png"
  cat > "${DEB_ROOT}/DEBIAN/control" <<EOF
Package: wordsmith
Version: ${VERSION}
Section: utils
Priority: optional
Architecture: ${DEB_ARCH}
Maintainer: SwarajJalkote
Description: Zero-telemetry, 100% local writing assistant for Linux
EOF
  DEB_FILE="${ROOT}/dist/wordsmith_${VERSION}_${DEB_ARCH}.deb"
  dpkg-deb --build "${DEB_ROOT}" "${DEB_FILE}"
  echo "Packaged ${DEB_FILE}"
else
  echo "dpkg-deb not found — skipped .deb (tarball ready at ${TARBALL})"
fi
