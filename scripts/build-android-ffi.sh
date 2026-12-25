#!/usr/bin/env bash
set -euo pipefail

# Builds `crates/wtw-ffi` (`libwtw_ffi.so`) for Android ABIs (`arm64-v8a` + `x86_64`)
# and stages `wtw_ffi.h` alongside `apps/android/app/src/main/cpp/wtw_jni.c`.
# Prerequisites:
#   rustup target add aarch64-linux-android x86_64-linux-android
#   cargo install cargo-ndk
#   ANDROID_NDK_HOME set

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${ROOT}/apps/android/app/src/main/jniLibs"
CPP_DIR="${ROOT}/apps/android/app/src/main/cpp"

if ! command -v cargo-ndk >/dev/null 2>&1; then
  echo "cargo-ndk is required: cargo install cargo-ndk" >&2
  exit 1
fi

mkdir -p "${OUT}" "${CPP_DIR}"
cargo ndk -t arm64-v8a -t x86_64 -o "${OUT}" build --release -p wtw-ffi --manifest-path "${ROOT}/Cargo.toml"
cp "${ROOT}/crates/wtw-ffi/include/wtw_ffi.h" "${CPP_DIR}/wtw_ffi.h"
echo "Built Android JNI libraries under ${OUT} and staged ${CPP_DIR}/wtw_ffi.h"
