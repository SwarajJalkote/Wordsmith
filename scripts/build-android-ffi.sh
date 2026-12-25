#!/usr/bin/env bash
set -euo pipefail

# Builds `crates/wtw-ffi` for Android ABIs (`arm64-v8a` + `x86_64`) into `apps/android/app/src/main/jniLibs/`.
# Prerequisites:
#   rustup target add aarch64-linux-android x86_64-linux-android
#   cargo install cargo-ndk
#   ANDROID_NDK_HOME set

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${ROOT}/apps/android/app/src/main/jniLibs"

if ! command -v cargo-ndk >/dev/null 2>&1; then
  echo "cargo-ndk is required: cargo install cargo-ndk" >&2
  exit 1
fi

mkdir -p "${OUT}"
cargo ndk -t arm64-v8a -t x86_64 -o "${OUT}" build --release -p wtw-ffi --manifest-path "${ROOT}/Cargo.toml"
echo "Built Android JNI libraries under ${OUT}"
