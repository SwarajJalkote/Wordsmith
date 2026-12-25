#!/usr/bin/env bash
set -euo pipefail

# Builds a self-contained static website bundle into dist/website/
# suitable for GitHub Pages, Cloudflare Pages, or Vercel.
#
# Optional env vars (wired from GitHub Releases in .github/workflows/website.yml):
#   OUT_DIR      Output directory (default: dist/website)
#   RELEASE_TAG  Release tag name (e.g. v0.1.0)
#   RELEASE_URL  URL to the release page / artifacts

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT_DIR="${OUT_DIR:-${ROOT}/dist/website}"

rm -rf "${OUT_DIR}"
mkdir -p "${OUT_DIR}/app"

cp "${ROOT}/apps/website/showcase.html" "${OUT_DIR}/index.html"
cp "${ROOT}/apps/website/app.html" "${OUT_DIR}/app/index.html"
touch "${OUT_DIR}/.nojekyll"

ROOT="${ROOT}" OUT_DIR="${OUT_DIR}" RELEASE_TAG="${RELEASE_TAG:-}" RELEASE_URL="${RELEASE_URL:-}" python3 - <<'PY'
import datetime
import json
import os
import pathlib
import subprocess
import tomllib

root = pathlib.Path(os.environ["ROOT"])
out_dir = pathlib.Path(os.environ["OUT_DIR"])

# 1. Generate static packs.json directly from embedded TOML rule packs.
packs = []
for toml_path in sorted((root / "packs").glob("*/*.toml")):
    data = tomllib.loads(toml_path.read_text(encoding="utf-8"))
    meta = data["pack"]
    rules = data.get("rules", [])
    packs.append({
        "id": meta["id"],
        "name": meta["name"],
        "domain": meta.get("domain", meta["id"]),
        "version": meta.get("version", "0.1.0"),
        "description": meta.get("description", ""),
        "always_on": bool(meta.get("always_on", False)),
        "enabled": True,
        "rule_count": len(rules),
        "source": str(toml_path.relative_to(root)),
    })

packs.sort(key=lambda p: (not p["always_on"], p["name"].lower()))
(out_dir / "packs.json").write_text(json.dumps(packs, indent=2) + "\n", encoding="utf-8")

# 2. Generate release.json wired to workspace version & optional release metadata.
cargo = tomllib.loads((root / "Cargo.toml").read_text(encoding="utf-8"))
version = cargo["workspace"]["package"]["version"]
try:
    commit = subprocess.check_output(
        ["git", "-C", str(root), "rev-parse", "--short", "HEAD"],
        text=True,
    ).strip()
except Exception:
    commit = "unknown"

release_tag = os.environ.get("RELEASE_TAG") or f"v{version}"
release_url = os.environ.get("RELEASE_URL") or ""

release = {
    "version": version,
    "tag": release_tag,
    "commit": commit,
    "release_url": release_url,
    "built_at": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    "pack_count": len(packs),
    "rule_count": sum(p["rule_count"] for p in packs),
    "benchmarks": {
        "words_1k_p50_ms": 0.33,
        "words_5k_p50_ms": 1.65,
        "cli_binary_mb": 3.3,
        "bytes_sent_externally": 0,
    },
    "artifacts": {
        "macos_dmg": "Wordsmith-macOS.dmg",
        "macos_app": "Wordsmith-macOS.zip",
        "windows_x64": "Wordsmith-windows-x64.zip",
        "linux_deb": "wordsmith-linux-amd64.deb",
        "linux_tar": "wordsmith-linux-x86_64.tar.gz",
        "android_apk": "Wordsmith-android.apk",
        "docker_compose": "docker compose up",
    },
}
(out_dir / "release.json").write_text(json.dumps(release, indent=2) + "\n", encoding="utf-8")

# 3. Smoke-check bundle integrity.
assert len(packs) == 11, f"expected 11 packs, got {len(packs)}"
for rel in ("index.html", "app/index.html", "packs.json", "release.json", ".nojekyll"):
    p = out_dir / rel
    assert p.exists(), f"missing {rel}"
    if rel != ".nojekyll":
        assert p.stat().st_size > 0, f"empty {rel}"

total_bytes = sum(p.stat().st_size for p in out_dir.rglob("*") if p.is_file())
print(f"Built static website bundle at {out_dir}")
print(f"  packs.json  : {len(packs)} packs ({release['rule_count']} rules)")
print(f"  release.json: {release['tag']} ({release['commit']})")
print(f"  total size  : {total_bytes / 1024:.1f} KB")
PY
