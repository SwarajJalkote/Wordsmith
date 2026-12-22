#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TOOLCHAIN_BIN="${HOME}/.rustup/toolchains/stable-aarch64-apple-darwin/bin"
if ! command -v cargo >/dev/null 2>&1 && [ -d "${TOOLCHAIN_BIN}" ]; then
  export PATH="${TOOLCHAIN_BIN}:$PATH"
fi

echo "==> Running Wordsmith Profiling Benchmarks (release)"
cargo run --release -p wtw-cli --manifest-path "${ROOT}/Cargo.toml" -- bench --words 1000 --iterations 100
cargo run --release -p wtw-cli --manifest-path "${ROOT}/Cargo.toml" -- bench --words 5000 --iterations 50

if [ -f "${ROOT}/apps/macos/Frameworks/wtw-ffi/libwtw_ffi.a" ]; then
  ls -lh "${ROOT}/apps/macos/Frameworks/wtw-ffi/libwtw_ffi.a"
fi
if [ -f "${ROOT}/target/release/wtw" ]; then
  ls -lh "${ROOT}/target/release/wtw"
fi
