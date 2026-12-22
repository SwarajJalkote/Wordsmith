#!/usr/bin/env bash
set -euo pipefail

# Runs the full Wordsmith Showcase Website (/) and interactive Web App (/app) inside Docker.
# On first run, downloads crates into the `wtw-cargo` volume; subsequent runs stay offline.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PORT="${WTW_PORT:-8080}"

echo "Starting Wordsmith inside Docker:"
echo "  Showcase Site : http://127.0.0.1:${PORT}/"
echo "  Full Web App  : http://127.0.0.1:${PORT}/app"
echo "Press Ctrl+C to stop."

docker run --rm --init -it \
  --add-host=host.docker.internal:host-gateway \
  -p "127.0.0.1:${PORT}:8080" \
  -v "${ROOT}:/work" \
  -v wtw-cargo:/usr/local/cargo/registry \
  -v wtw-target:/tmp/wtw-target \
  -v wtw-data:/data \
  -e CARGO_TARGET_DIR=/tmp/wtw-target \
  -e WTW_DATA_DIR=/data \
  -e WTW_BIND_ADDR=0.0.0.0:8080 \
  -e WTW_WEB_DIR=/work/apps/website \
  -w /work rust:1.88-slim \
  sh -c 'if [ -d /usr/local/cargo/registry/cache ] && [ -n "$(ls -A /usr/local/cargo/registry/cache 2>/dev/null)" ]; then exec cargo run --offline -p wtw-sandbox; else echo "First run: populating wtw-cargo cache volume..."; exec cargo run -p wtw-sandbox; fi'
