# Wordsmith — Quick Start Guide

This guide covers running **Wordsmith** on **Localhost (Docker Compose)**, **macOS**, **Windows 11**, **Android**, and **iOS / iPadOS**.

> **Privacy note:** Wordsmith runs **100% locally** (`0 bytes` sent to external APIs). No cloud account or API key is required.

---

## Support Matrix

| Device / Target | Available Today | Status |
| :--- | :--- | :--- |
| **Localhost (Docker Compose)** | Full Web App + Showcase + Local Ollama (`qwen3:1.7b`) + HTTPS | **Ready** |
| **macOS** | Native SwiftUI overlay app, CLI, VS Code extension, Docker Web App | **Ready** |
| **Windows 11** | Docker Desktop Web App, Rust CLI (`wtw`), VS Code extension | Native WinUI 3 planned *(Phase 8)* |
| **Android** | Web App in Chrome via trusted local Wi-Fi (PWA-style home screen shortcut) | No native APK yet |
| **iOS / iPadOS** | Web App in Safari via trusted local Wi-Fi (Add to Home Screen) | No native app yet |

---

## 1. Localhost (Docker Compose — Recommended)

Works on **macOS**, **Windows (WSL 2 / Docker Desktop)**, and **Linux** with zero host installs of Rust, Ollama, or TLS certificates.

### Prerequisites
- Docker Desktop (or OrbStack on macOS) running
- ~3 GB free disk space (`rust:1.88-slim`, `ollama/ollama`, `qwen3:1.7b` model)

### Start everything (one command)
```bash
git clone <your-repo-url>
cd Wordsmith
docker compose up
```

What starts automatically:
1. **`ollama`** (`wtw-ollama`) — local LLM server bound to `127.0.0.1:11434`
2. **`ollama-pull`** — downloads **`qwen3:1.7b`** once into volume `wtw-ollama`
3. **`certs`** — generates a local self-signed TLS cert once into volume `wtw-certs` (does **not** modify your OS Keychain)
4. **`sandbox`** (`wtw-sandbox`) — Rust `wtw-core` + web server bound to `127.0.0.1:8080`
5. **`https`** (`wtw-https`) — Nginx HTTPS proxy bound to `127.0.0.1:8443`

### Open in your browser
- **Full Web App (HTTP):** `http://127.0.0.1:8080/app`
- **Full Web App (HTTPS):** `https://127.0.0.1:8443/app` *(click **Advanced → Proceed** once for the self-signed cert)*
- **Showcase Website:** `http://127.0.0.1:8080/`

### Stop & clean up
- Press **`Ctrl+C`** in the `docker compose up` terminal to stop the entire stack cleanly.
- Remove stopped containers & network (keeps all your data/models/certs):
  ```bash
  docker compose down
  ```
- Optional overrides:
  ```bash
  WTW_MODEL=qwen3:1.7b WTW_PORT=8080 WTW_HTTPS_PORT=8443 docker compose up
  ```

### Persistent storage
All state survives container restarts and deletions in named Docker volumes:

| Volume | Stores |
| :--- | :--- |
| `wtw-data` | `macos.toml`, `dictionary.toml`, `stats.json` (Overview telemetry), `history.json` (Fix History) |
| `wtw-ollama` | Downloaded local model weights (`qwen3:1.7b`) |
| `wtw-cargo` | Cached Rust crates (offline after first run) |
| `wtw-target` | Compiled Rust build artifacts (fast restarts) |
| `wtw-certs` | Local self-signed TLS certificate |

> To wipe **everything** including history, dictionary, and models: `docker compose down -v`.

### Static Showcase Build (Optional)
Generate a standalone static site (`dist/website/`) for GitHub Pages, Cloudflare Pages, or Vercel:
```bash
./scripts/build-website.sh
```

---

## 2. macOS

### Option A — Web App via Docker Compose *(zero macOS security prompts)*
Use [Section 1](#1-localhost-docker-compose--recommended) above. Ideal for corporate Macs where unsigned binaries are restricted.

### Option B — Native macOS App (SwiftUI Preview / Local Build)
Requires macOS Command Line Tools (no Xcode required for `run-macos.sh` / `test-macos.sh`):
```bash
# Run the sandboxed macOS Writing Overlay preview
./scripts/run-macos.sh

# Package a local Wordsmith.app bundle (unsigned unless codesign env vars are set)
./scripts/package-macos.sh
```
For system-wide checking across Mail, Slack, Notes, and browsers, grant **Accessibility** permission in **System Settings → Privacy & Security → Accessibility** when prompted.

### Option C — CLI & Editor (No Docker)
```bash
# Lint markdown/docs directly from Terminal
cargo run -p wtw-cli -- check README.md --pack tech-docs

# Run release latency benchmark
./scripts/profile-bench.sh
```

---

## 3. Windows 11

> Native system-wide Windows 11 overlay (`IUIAutomation`, `IsPassword` auto-pause, WinUI 3 Settings, `wtw_ffi.dll`) is planned under **Phase 8**.

Available on Windows 11 **today**:

### Option A — Web App via Docker Desktop (WSL 2 backend)
1. Install **Docker Desktop for Windows** with the **WSL 2** backend enabled.
2. Open PowerShell or Windows Terminal in the repo folder:
   ```powershell
   docker compose up
   ```
3. Open `http://127.0.0.1:8080/app` (or `https://127.0.0.1:8443/app`).
4. Press `Ctrl+C` to stop, and `docker compose down` to remove stopped containers.

### Option B — CLI (`wtw`) via Rustup
```powershell
cargo run --release -p wtw-cli -- check .\docs\ --pack tech-docs
```

### Option C — VS Code Extension (`wtw-lsp`)
Build the LSP server with `cargo build --release -p wtw-lsp` and load `extensions/vscode` as a local extension pointing at the compiled `wtw-lsp.exe`.

---

## 4. Android

> There is currently **no native Android APK**. Use the Wordsmith Web App on your phone by connecting over your **trusted private home/office Wi-Fi** to a Mac, Windows, or Linux host running `docker compose`.

### Setup
1. On the host machine running Docker, find its local LAN IP address:
   - **macOS:** `ipconfig getifaddr en0` (e.g. `192.168.1.42`)
   - **Windows:** `ipconfig` → **IPv4 Address**
   - **Linux:** `hostname -I`
2. Create a local override file **`docker-compose.override.yml`** (do **not** commit it if shared) to expose **only** the app ports on your LAN IP:
   ```yaml
   services:
     sandbox:
       ports: !override
         - "127.0.0.1:8080:8080"
         - "192.168.1.42:8080:8080"   # Replace with your host LAN IP
     https:
       ports: !override
         - "127.0.0.1:8443:443"
         - "192.168.1.42:8443:443"    # Replace with your host LAN IP
   ```
   *(Keep Ollama on `127.0.0.1:11434` — Android only needs to reach `sandbox`/`https`.)*
3. Start the stack:
   ```bash
   docker compose up
   ```
   If blocked, allow TCP port `8080` (or `8443`) on your host firewall for your private network only.
4. On Android **Chrome**, open:
   - `http://192.168.1.42:8080/app` (or `https://192.168.1.42:8443/app` → **Advanced → Proceed**)
5. *(Optional)* Tap **⋮ → Add to Home screen** for an app-like shortcut.

> **Security warning:** Only expose LAN ports on a **trusted private Wi-Fi network**. Delete `docker-compose.override.yml` and run `docker compose down` when done (especially before joining public Wi-Fi).

---

## 5. iOS / iPadOS

> There is currently **no native iOS app**. Use Safari against your trusted LAN Docker host just like Android.

### Setup
1. Follow steps **1–3** from the [Android section](#4-android) on your Mac/PC/Linux host to bind `8080` / `8443` to your LAN IP.
2. On iPhone / iPad **Safari**, open:
   - `http://192.168.1.42:8080/app` (recommended on private LAN to avoid self-signed cert warnings)
   - *or* `https://192.168.1.42:8443/app` → tap **Show Details → visit this website** once.
3. *(Optional)* Tap **Share → Add to Home Screen** to launch Wordsmith full-screen like an app.

> **Alternative for mobile-only viewing:** A statically deployed `dist/website/` build (GitHub Pages / Cloudflare Pages / Vercel) lets you browse the showcase page without a host machine, though live AI rewrites require a reachable `wtw-sandbox` + Ollama backend.

---

## Troubleshooting

| Issue | Fix |
| :--- | :--- |
| Container name conflict (`wtw-ollama` / `wtw-sandbox` already in use) | Stop and remove old standalone containers once: `docker stop wtw-sandbox wtw-https wtw-ollama && docker rm wtw-ollama` |
| **Ollama Offline** in Local AI Engine | Wait a few seconds for `ollama-pull` to finish on first run, then click **↻ Refresh Status**. Check logs with `docker compose logs ollama ollama-pull`. |
| Browser shows **"Your connection is not private"** on `:8443` | Expected for the local self-signed cert (your OS Keychain is untouched). Click **Advanced → Proceed** once, or use `http://127.0.0.1:8080/app`. |
| Phone cannot reach `192.168.x.x:8080` | Confirm both devices are on the same Wi-Fi (not Guest/isolated Wi-Fi), check your host firewall, and verify `docker-compose.override.yml` has the right LAN IP. |
| Want to verify everything passes locally | Run `./scripts/verify-all.sh` (macOS) or `cargo test --workspace --offline` (any OS). |
