#!/usr/bin/env bash
set -euo pipefail

# Builds `crates/wtw-ffi` as a macOS static library and packages either:
#   - `apps/macos/Frameworks/WtwFFI.xcframework` (when `xcodebuild` is available), or
#   - `apps/macos/Frameworks/wtw-ffi/` (libwtw_ffi.a + include headers, for CommandLineTools-only Macs).

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TOOLCHAIN_BIN="${HOME}/.rustup/toolchains/stable-aarch64-apple-darwin/bin"

if ! command -v cargo >/dev/null 2>&1 && [ -d "${TOOLCHAIN_BIN}" ]; then
  export PATH="${TOOLCHAIN_BIN}:$PATH"
fi

if [ -f "${ROOT}/scripts/env.sh" ] && ! command -v cargo >/dev/null 2>&1; then
  # shellcheck disable=SC1091
  source "${ROOT}/scripts/env.sh"
fi

OUT_ROOT="${ROOT}/apps/macos/Frameworks"
STAGING="${OUT_ROOT}/wtw-ffi"
INCLUDE_SRC="${ROOT}/crates/wtw-ffi/include"
LIB_SRC="${ROOT}/target/release/libwtw_ffi.a"

echo "Building wtw-ffi (release)..."
cargo build --release -p wtw-ffi --manifest-path "${ROOT}/Cargo.toml"

rm -rf "${STAGING}"
mkdir -p "${STAGING}/include"
cp "${LIB_SRC}" "${STAGING}/libwtw_ffi.a"
cp "${INCLUDE_SRC}/wtw_ffi.h" "${STAGING}/include/wtw_ffi.h"
cp "${INCLUDE_SRC}/module.modulemap" "${STAGING}/include/module.modulemap"

if command -v xcodebuild >/dev/null 2>&1 && xcodebuild -version >/dev/null 2>&1; then
  XCFRAMEWORK="${OUT_ROOT}/WtwFFI.xcframework"
  rm -rf "${XCFRAMEWORK}"
  xcodebuild -create-xcframework \
    -library "${STAGING}/libwtw_ffi.a" \
    -headers "${STAGING}/include" \
    -output "${XCFRAMEWORK}"
  echo "Packaged ${XCFRAMEWORK}"
else
  echo "Staged ${STAGING}/libwtw_ffi.a + include/ (full Xcode not installed; skipped .xcframework wrapper)"
fi
