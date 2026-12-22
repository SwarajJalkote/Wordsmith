#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TOOLCHAIN_BIN="${HOME}/.rustup/toolchains/stable-aarch64-apple-darwin/bin"
if ! command -v cargo >/dev/null 2>&1 && [ -d "${TOOLCHAIN_BIN}" ]; then
  export PATH="${TOOLCHAIN_BIN}:$PATH"
fi

echo "==> 1/4 Rust workspace tests"
cargo test --workspace --manifest-path "${ROOT}/Cargo.toml"

echo "==> 2/4 Build wtw-ffi staticlib"
"${ROOT}/scripts/build-xcframework.sh"

echo "==> 3/4 macOS Swift tests"
"${ROOT}/scripts/test-macos.sh"

echo "==> 4/4 Live Rust <-> Swift C ABI round-trip"
"${ROOT}/scripts/test-ffi-swift.sh"

echo "ALL CHECKS PASSED"
