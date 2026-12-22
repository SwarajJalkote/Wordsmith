#!/usr/bin/env bash
set -euo pipefail

# Runs the interactive Wordsmith Browser Sandbox inside Docker (zero unsigned macOS apps).
# Reuses `wtw-cargo` and `wtw-target` volumes so subsequent runs work completely offline.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PORT="${WTW_PORT:-8080}"

echo "Starting Wordsmith Browser Sandbox on http://127.0.0.1:${PORT}"
echo "Press Ctrl+C to stop."

docker run --rm -it \
  -p "127.0.0.1:${PORT}:8080" \
  -v "${ROOT}:/work" \
  -v wtw-cargo:/usr/local/cargo/registry \
  -v wtw-target:/tmp/wtw-target \
  -e CARGO_TARGET_DIR=/tmp/wtw-target \
  -e WTW_BIND_ADDR=0.0.0.0:8080 \
  -e WTW_INDEX_PATH=/work/apps/website/index.html \
  -w /work rust:1.88-slim \
  cargo run --offline -p wtw-sandbox
