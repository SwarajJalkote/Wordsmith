#!/usr/bin/env bash
set -euo pipefail

# Runs Ollama + a tiny quantized model strictly inside Docker (zero host macOS install).
# Data is cached in the `wtw-ollama` Docker volume and bound only to 127.0.0.1:11434.

MODEL="${WTW_MODEL:-qwen2.5:0.5b}"
CONTAINER="wtw-ollama"

if ! docker ps -a --format '{{.Names}}' | grep -qx "${CONTAINER}"; then
  echo "Starting ${CONTAINER} container (bound to 127.0.0.1:11434)..."
  docker run -d \
    --name "${CONTAINER}" \
    -p 127.0.0.1:11434:11434 \
    -v wtw-ollama:/root/.ollama \
    ollama/ollama:latest >/dev/null
else
  docker start "${CONTAINER}" >/dev/null || true
fi

echo "Pulling lightweight model '${MODEL}' (cached in wtw-ollama volume)..."
docker exec -it "${CONTAINER}" ollama pull "${MODEL}"

echo "Ready! Ollama is serving '${MODEL}' on http://127.0.0.1:11434"
echo "To stop later: docker stop ${CONTAINER}"
