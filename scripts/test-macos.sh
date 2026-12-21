#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CLT_FRAMEWORKS="/Library/Developer/CommandLineTools/Library/Developer/Frameworks"

cd "$ROOT/apps/macos"
swift test \
  --build-system native \
  --disable-xctest \
  --enable-swift-testing \
  -Xswiftc "-F${CLT_FRAMEWORKS}" \
  -Xlinker "-F${CLT_FRAMEWORKS}" \
  -Xlinker -rpath -Xlinker "${CLT_FRAMEWORKS}"
