# Wordsmith

**A free, open-source, private writing assistant that runs on your own device.**

Catch typos, fix grammar, tighten wordy sentences, and polish your tone—without sending a single word to the cloud. No accounts, no subscriptions, no tracking.

[![License: Apache-2.0](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)
[![Privacy: 100% Local](https://img.shields.io/badge/privacy-100%25%20local-brightgreen.svg)](#features)
[![Languages: 5](https://img.shields.io/badge/languages-EN%20%7C%20ES%20%7C%20ZH%20%7C%20HI%20%7C%20FR-indigo.svg)](#features)

<p align="center">
  <img src="uxpilot/screens/writing_overlay.jpg" alt="Wordsmith inline writing overlay fixing grammar and clarity issues" width="880" />
</p>

---

## What It Does

Wordsmith works like Grammarly, except everything happens right on your computer:

- **Checks as you write** — spots spelling, grammar, repetition, passive voice, and unclear phrasing in milliseconds.
- **Fixes in one click** — accept individual suggestions or apply all fixes at once without losing your focus.
- **Respects your privacy** — your text never leaves your device, and password fields are automatically ignored.
- **Adds optional AI rewrites** — when you want a friendlier, more concise, or more professional tone, run a lightweight AI model locally (or optionally plug in your own API key).

---

## Features

- **100% Private & Offline:** Zero telemetry, zero accounts, zero cloud keystroke logging.
- **Instant Checks:** Powered by a fast local engine that catches errors in milliseconds with no lag.
- **Smart Writing Styles:** Switch between rule packs built for everyday prose, chat messages, emails, technical docs, academic writing, legal text, and AI prompts.
- **5 Languages Built In:** Supports **English**, **Spanish**, **Mandarin Chinese**, **Hindi**, and **French** with automatic language detection.
- **Custom Dictionary:** Add names, brands, and technical terms so Wordsmith stops flagging them.
- **Auto-Paused Where It Matters:** Never inspects password fields, password managers (like 1Password or Bitwarden), or terminal apps.
- **Smart Typo Recovery:** Catches messy keyboard-mash typos too (for example, `roaasdasdasddmap` → `roadmap`).
- **Optional Local AI (No Docker Needed for Apps):** Connect [Ollama](https://ollama.com) with a lightweight model (`qwen3:1.7b`) for grammar, clarity, concise, friendly, and professional rewrites.
- **Optional Bring-Your-Own-Key (Off by Default):** For older laptops without enough memory for local AI, you can optionally add your own cloud API key in settings.

---

## Screenshots

*Interface previews of the Wordsmith desktop experience:*

| Overview & Stats | Rule Packs & Live Scratchpad |
| :---: | :---: |
| ![Wordsmith Overview dashboard](uxpilot/screens/overview_page.jpg) | ![Wordsmith Domain Rule Packs and live scratchpad](uxpilot/screens/rule_packs_window.jpg) |

| App Routing & Privacy Guard | Custom Dictionary |
| :---: | :---: |
| ![Wordsmith App Routing and privacy settings](uxpilot/screens/app_routing_window.jpg) | ![Wordsmith Custom Dictionary](uxpilot/screens/custom_dictionary_page.jpg) |

<p align="center">
  <img src="uxpilot/screens/menu_bar_popup.jpg" alt="Wordsmith macOS menu bar quick toggle" width="520" />
</p>

> Want a quick walkthrough? View the animated preview at [uxpilot/videos/video-from-screens.gif](uxpilot/videos/video-from-screens.gif).

---

## Apps & Downloads

Check the **[GitHub Releases](https://github.com/SwarajJalkote/Wordsmith/releases/latest)** page for published installers as they roll out.

| Platform | Status | How to Get It |
| :--- | :--- | :--- |
| **macOS** | Ready *(preview)* | [Download `.dmg`](https://github.com/SwarajJalkote/Wordsmith/releases/latest/download/Wordsmith-macOS.dmg) · [`.zip`](https://github.com/SwarajJalkote/Wordsmith/releases/latest/download/Wordsmith-macOS.zip) |
| **Windows 11** | Ready *(preview)* | [Download `.zip` (x64)](https://github.com/SwarajJalkote/Wordsmith/releases/latest/download/Wordsmith-windows-x64.zip) |
| **Linux** | Ready *(preview)* | [Download `.deb`](https://github.com/SwarajJalkote/Wordsmith/releases/latest/download/wordsmith-linux-amd64.deb) · [`.tar.gz`](https://github.com/SwarajJalkote/Wordsmith/releases/latest/download/wordsmith-linux-x86_64.tar.gz) |
| **Web App (Localhost)** | Ready | Run locally in minutes with [Docker](#run-it-locally) |
| **VS Code** | Available | Local extension in [`extensions/vscode/`](extensions/vscode) |

---

## Run It Locally

### Option 1: Easiest Way — Docker (macOS, Windows, Linux)

No need to install Rust, AI tools, or certificates. Just make sure **Docker Desktop** (or OrbStack) is running.

```bash
git clone https://github.com/SwarajJalkote/Wordsmith.git
cd Wordsmith
docker compose up
```

Then open your browser:

- **Web App:** `http://127.0.0.1:8080/app`
- **Showcase Page:** `http://127.0.0.1:8080/`

Press **`Ctrl+C`** in the terminal to stop. Your settings, custom dictionary, and fix history are saved automatically.

> The first run downloads the lightweight `qwen3:1.7b` AI model so rewrites work offline right away.

### Option 2: macOS Native Preview

On macOS (with Command Line Tools installed):

```bash
./scripts/run-macos.sh
```

### Option 3: Use Local AI Without Docker

If you are using the desktop app and want one-click AI rewrites:

1. Install [Ollama](https://ollama.com).
2. Run:
   ```bash
   ollama pull qwen3:1.7b
   ```
3. Open **Local AI Engine** inside Wordsmith — it detects Ollama automatically.

### Need Help With Another Device?

See the full **[Quick Start Guide](docs/QUICK_START.md)** for macOS, Windows 11, Linux, HTTPS access, and troubleshooting.

---

## Contributing

Contributions are welcome—whether it's fixing a bug, improving a language pack, or suggesting a new writing rule.

1. Fork the repo and create a branch (`git checkout -b my-change`).
2. Make your changes and commit them.
3. Open a Pull Request.

### Project Docs

- [Quick Start Guide (all devices)](docs/QUICK_START.md)
- [Development Plan](PLAN.md)
- [Implementation Status](IMPLEMENTATION_STATUS.md)
- [Technical Design](docs/LLD.md)
- [Release & Hosting Guide](docs/RELEASE_AND_HOSTING.md)

---

## License

Licensed under the [Apache License 2.0](LICENSE).

---

<p align="center">Made with ❤️ from India</p>
