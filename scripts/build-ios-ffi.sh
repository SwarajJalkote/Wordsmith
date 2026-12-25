#!/usr/bin/env bash
set -euo pipefail

# Builds `crates/wtw-ffi` for iOS device (`arm64`) + Simulator (`arm64`) and creates
# `apps/ios/Frameworks/WtwFFI.xcframework` (requires Xcode & rustup iOS targets).

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${ROOT}/apps/ios/Frameworks/WtwFFI.xcframework"
HEADERS="${ROOT}/crates/wtw-ffi/include"

cargo build --release -p wtw-ffi --target aarch64-apple-ios --manifest-path "${ROOT}/Cargo.toml"
cargo build --release -p wtw-ffi --target aarch64-apple-ios-sim --manifest-path "${ROOT}/Cargo.toml"

rm -rf "${OUT}"
mkdir -p "$(dirname "${OUT}")"
xcodebuild -create-xcframework \
  -library "${ROOT}/target/aarch64-apple-ios/release/libwtw_ffi.a" -headers "${HEADERS}" \
  -library "${ROOT}/target/aarch64-apple-ios-sim/release/libwtw_ffi.a" -headers "${HEADERS}" \
  -output "${OUT}"

echo "Built ${OUT}"
