#!/usr/bin/env bash
set -euo pipefail

# Packages `Wordsmith.app` bundle from SwiftPM release build (`T7.3`).
# Optional signing: set CODESIGN_IDENTITY to sign (and NOTARY_PROFILE to notarize).

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIST="${ROOT}/dist"
APP="${DIST}/Wordsmith.app"
VERSION="${VERSION:-0.1.0}"
CLT_FRAMEWORKS="/Library/Developer/CommandLineTools/Library/Developer/Frameworks"

"${ROOT}/scripts/build-xcframework.sh"

cd "${ROOT}/apps/macos"
if command -v xcodebuild >/dev/null 2>&1 && xcodebuild -version >/dev/null 2>&1; then
  swift build -c release
elif [ -d "${CLT_FRAMEWORKS}" ]; then
  swift build -c release \
    --build-system native \
    -Xswiftc "-F${CLT_FRAMEWORKS}" \
    -Xlinker "-F${CLT_FRAMEWORKS}" \
    -Xlinker -rpath -Xlinker "${CLT_FRAMEWORKS}"
else
  swift build -c release
fi

rm -rf "${APP}"
mkdir -p "${APP}/Contents/MacOS" "${APP}/Contents/Resources"
cp "${ROOT}/apps/macos/.build/release/WordsmithApp" "${APP}/Contents/MacOS/Wordsmith"

cat > "${APP}/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDisplayName</key><string>Wordsmith</string>
  <key>CFBundleExecutable</key><string>Wordsmith</string>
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
  codesign --force --options runtime --sign "${CODESIGN_IDENTITY}" "${APP}"
fi

echo "Packaged ${APP}"
