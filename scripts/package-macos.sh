#!/usr/bin/env bash
set -euo pipefail

# Packages `Wordsmith.app` bundle from SwiftPM release build (`T7.3`).
# Optional env vars:
#   VERSION            Bundle short version (default: 0.1.0)
#   CODESIGN_IDENTITY  Developer ID Application identity to sign the bundle
#   NOTARY_PROFILE     Keychain profile name for `xcrun notarytool` notarization & stapling
#   CREATE_DMG=1       Also build a drag-to-Applications DMG at dist/Wordsmith-macOS.dmg
#   BUILD_UNIVERSAL=1  Build arm64 + x86_64 universal binary (requires rustup target x86_64-apple-darwin)

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIST="${ROOT}/dist"
APP="${DIST}/Wordsmith.app"
DMG="${DIST}/Wordsmith-macOS.dmg"
ICON_SRC="${ROOT}/apps/macos/Resources/AppIcon.icns"
VERSION="${VERSION:-0.1.0}"
CLT_FRAMEWORKS="/Library/Developer/CommandLineTools/Library/Developer/Frameworks"

if [ "${BUILD_UNIVERSAL:-0}" = "1" ]; then
  echo "Building universal Rust staticlib (arm64 + x86_64)..."
  cargo build --release -p wtw-ffi --target aarch64-apple-darwin --manifest-path "${ROOT}/Cargo.toml"
  cargo build --release -p wtw-ffi --target x86_64-apple-darwin --manifest-path "${ROOT}/Cargo.toml"
  mkdir -p "${ROOT}/apps/macos/Frameworks/wtw-ffi/include"
  lipo -create \
    "${ROOT}/target/aarch64-apple-darwin/release/libwtw_ffi.a" \
    "${ROOT}/target/x86_64-apple-darwin/release/libwtw_ffi.a" \
    -output "${ROOT}/apps/macos/Frameworks/wtw-ffi/libwtw_ffi.a"
  cp "${ROOT}/crates/wtw-ffi/include/wtw_ffi.h" "${ROOT}/apps/macos/Frameworks/wtw-ffi/include/wtw_ffi.h"
  cp "${ROOT}/crates/wtw-ffi/include/module.modulemap" "${ROOT}/apps/macos/Frameworks/wtw-ffi/include/module.modulemap"
else
  "${ROOT}/scripts/build-xcframework.sh"
fi

cd "${ROOT}/apps/macos"
SWIFT_FLAGS=(-c release)
if [ "${BUILD_UNIVERSAL:-0}" = "1" ]; then
  SWIFT_FLAGS+=(--arch arm64 --arch x86_64)
fi

SWIFT_BUILD_ARGS=("${SWIFT_FLAGS[@]}")
if ! (command -v xcodebuild >/dev/null 2>&1 && xcodebuild -version >/dev/null 2>&1) && [ -d "${CLT_FRAMEWORKS}" ]; then
  SWIFT_BUILD_ARGS+=(
    --build-system native
    -Xswiftc "-F${CLT_FRAMEWORKS}"
    -Xlinker "-F${CLT_FRAMEWORKS}"
    -Xlinker -rpath -Xlinker "${CLT_FRAMEWORKS}"
  )
fi

swift build "${SWIFT_BUILD_ARGS[@]}"

BIN_PATH="$(swift build "${SWIFT_BUILD_ARGS[@]}" --show-bin-path)/WordsmithApp"
if [ ! -f "${BIN_PATH}" ]; then
  BIN_PATH="${ROOT}/apps/macos/.build/release/WordsmithApp"
fi

rm -rf "${APP}"
mkdir -p "${APP}/Contents/MacOS" "${APP}/Contents/Resources"
cp "${BIN_PATH}" "${APP}/Contents/MacOS/Wordsmith"

if [ -f "${ICON_SRC}" ]; then
  cp "${ICON_SRC}" "${APP}/Contents/Resources/AppIcon.icns"
fi

cat > "${APP}/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDisplayName</key><string>Wordsmith</string>
  <key>CFBundleExecutable</key><string>Wordsmith</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleIdentifier</key><string>dev.wordsmith.macos</string>
  <key>CFBundleName</key><string>Wordsmith</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSAccessibilityUsageDescription</key><string>Wordsmith reads the currently focused text field locally to check spelling, grammar, and style. Password fields and blocked apps are never inspected.</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

if [ -n "${CODESIGN_IDENTITY:-}" ]; then
  echo "Signing ${APP} with ${CODESIGN_IDENTITY}..."
  codesign --force --options runtime --timestamp --sign "${CODESIGN_IDENTITY}" "${APP}"
  codesign --verify --strict --verbose=2 "${APP}"
fi

if [ "${CREATE_DMG:-0}" = "1" ]; then
  echo "Creating ${DMG}..."
  STAGE_DIR="$(mktemp -d)"
  trap 'rm -rf "${STAGE_DIR}"' EXIT
  cp -R "${APP}" "${STAGE_DIR}/Wordsmith.app"
  ln -s /Applications "${STAGE_DIR}/Applications"
  rm -f "${DMG}"
  hdiutil create -volname "Wordsmith" -srcfolder "${STAGE_DIR}" -ov -format UDZO "${DMG}"
  if [ -n "${CODESIGN_IDENTITY:-}" ]; then
    codesign --force --timestamp --sign "${CODESIGN_IDENTITY}" "${DMG}"
  fi
  echo "Packaged ${DMG}"
fi

if [ -n "${NOTARY_PROFILE:-}" ]; then
  SUBMIT_TARGET="${APP}"
  if [ -f "${DMG}" ] && [ "${CREATE_DMG:-0}" = "1" ]; then
    SUBMIT_TARGET="${DMG}"
  else
    NOTARY_ZIP="${DIST}/Wordsmith-notary.zip"
    rm -f "${NOTARY_ZIP}"
    ditto -c -k --sequesterRsrc --keepParent "${APP}" "${NOTARY_ZIP}"
    SUBMIT_TARGET="${NOTARY_ZIP}"
  fi
  echo "Submitting ${SUBMIT_TARGET} for Apple notarization (profile: ${NOTARY_PROFILE})..."
  xcrun notarytool submit "${SUBMIT_TARGET}" --keychain-profile "${NOTARY_PROFILE}" --wait
  if [ "${SUBMIT_TARGET}" = "${DMG}" ]; then
    xcrun stapler staple "${DMG}"
  else
    xcrun stapler staple "${APP}"
    rm -f "${DIST}/Wordsmith-notary.zip"
  fi
  echo "Notarized and stapled ${SUBMIT_TARGET}"
fi

echo "Packaged ${APP}"
