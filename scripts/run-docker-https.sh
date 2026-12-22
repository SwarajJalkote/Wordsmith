#!/usr/bin/env bash
set -euo pipefail

# Adds a self-signed HTTPS reverse proxy strictly inside Docker on https://127.0.0.1:8443
# (forwards to wtw-sandbox on 127.0.0.1:8080). Never modifies your macOS Keychain.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
HTTPS_PORT="${WTW_HTTPS_PORT:-8443}"
CERT_VOL="wtw-certs"
CONTAINER="wtw-https"

docker rm -f "${CONTAINER}" >/dev/null 2>&1 || true

# Generate a local self-signed certificate inside Docker (cached in volume `wtw-certs`).
docker run --rm \
  -v "${CERT_VOL}:/certs" \
  alpine:3.20 \
  sh -c 'if [ ! -f /certs/localhost.crt ]; then apk add --no-cache openssl >/dev/null && openssl req -x509 -nodes -days 365 -newkey rsa:2048 -keyout /certs/localhost.key -out /certs/localhost.crt -subj "/CN=localhost" -addext "subjectAltName=DNS:localhost,IP:127.0.0.1"; fi'

docker run -d --rm --init \
  --name "${CONTAINER}" \
  --add-host=host.docker.internal:host-gateway \
  -p "127.0.0.1:${HTTPS_PORT}:443" \
  -v "${CERT_VOL}:/etc/nginx/certs:ro" \
  -v "${ROOT}/apps/website/nginx-https.conf:/etc/nginx/conf.d/default.conf:ro" \
  nginx:alpine >/dev/null

echo "HTTPS ready at https://127.0.0.1:${HTTPS_PORT}/app (and https://localhost:${HTTPS_PORT}/app)"
echo "Note: Self-signed cert (macOS Keychain untouched) — click Advanced -> Proceed in your browser once."
echo "To stop: docker stop ${CONTAINER}"
