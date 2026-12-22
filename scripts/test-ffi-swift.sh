#!/usr/bin/env bash
set -euo pipefail

# Verifies live Rust <-> Swift C ABI interop by compiling and running a small Swift driver
# linked directly against `apps/macos/Frameworks/wtw-ffi/libwtw_ffi.a`.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FFI_DIR="${ROOT}/apps/macos/Frameworks/wtw-ffi"

if [ ! -f "${FFI_DIR}/libwtw_ffi.a" ]; then
  "${ROOT}/scripts/build-xcframework.sh"
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TMP_DIR}"' EXIT

cat > "${TMP_DIR}/main.swift" <<'EOF'
import Foundation
import WtwFFI

func readAndFree(_ ptr: UnsafeMutablePointer<CChar>?) -> String {
    guard let ptr else { fatalError("FFI returned null") }
    defer { wtw_string_free(ptr) }
    return String(cString: ptr)
}

let version = readAndFree(wtw_engine_version())
assert(version.contains("\"ok\":true"), "version envelope failed: \(version)")

let handle = wtw_engine_new()
assert(handle != nil, "wtw_engine_new returned nil")
defer { wtw_engine_free(handle) }

let lint = readAndFree(wtw_lint(handle, "We has teh bug simply here.", "[\"general\",\"tech-docs\"]"))
assert(lint.contains("GRM-0142"), "missing GRM-0142 in \(lint)")
assert(lint.contains("TD001"), "missing TD001 in \(lint)")

let blocked = readAndFree(wtw_lint_for_app(handle, "We has teh bug.", "com.1password.1password"))
assert(blocked.contains("\"diagnostics\":[]"), "1Password was not hard-blocked: \(blocked)")

let snap = readAndFree(wtw_telemetry_snapshot(handle, 5))
assert(snap.contains("\"bytes_sent\":0"), "zero-network invariant failed: \(snap)")

print("PASS: Live Rust <-> Swift C ABI round-trip verified!")
print("  version: \(version)")
print("  blocked: \(blocked)")
EOF

swiftc \
  -I "${FFI_DIR}/include" \
  -L "${FFI_DIR}" \
  -lwtw_ffi \
  -framework Security \
  -framework CoreFoundation \
  "${TMP_DIR}/main.swift" \
  -o "${TMP_DIR}/ffi_roundtrip"

"${TMP_DIR}/ffi_roundtrip"
