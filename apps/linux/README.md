# Wordsmith for Linux

Zero-telemetry, 100% local writing assistant for Linux (**Wayland** & **X11**).

## Features
- **Instant offline linting** powered directly by `wtw-core` (`11` rule packs / `59` rules across English, Spanish, Mandarin Chinese, Hindi, and French).
- **Privacy tiers built in:** hard-blocks `1password`, `bitwarden`, `keepassxc`, and `org.gnome.seahorse`; shields terminals (`gnome-terminal`, `konsole`, `alacritty`, `kitty`, `wezterm`, `foot`, `xterm`) by default.
- **Wayland & X11 selection/clipboard watcher:** uses `wl-paste` (Wayland) or `xclip`/`xsel` (X11) with desktop notifications via `notify-send`.
- **Optional 1-click Local AI probe:** loopback-locked check for Ollama (`127.0.0.1:11434`, `qwen3:1.7b`).

## Quick Start

```bash
# Build & run tests
cargo test -p wtw-linux

# Environment check (Wayland/X11, tools, Ollama)
cargo run --release -p wtw-linux -- doctor

# Check text directly (auto-detects language)
cargo run --release -p wtw-linux -- check "I think we has a solid plan."

# Check a markdown/text file as JSON
cargo run --release -p wtw-linux -- check --file README.md --json

# Check privacy routing for an app
cargo run --release -p wtw-linux -- privacy 1password

# Run background clipboard watcher with desktop notifications
cargo run --release -p wtw-linux -- daemon
```

## Packaging
```bash
./scripts/package-linux.sh
```
Outputs `dist/wordsmith-linux-<arch>.tar.gz`, plus `dist/wordsmith_<version>_<arch>.deb` when `dpkg-deb` is available.

## Configuration
Copy `apps/linux/config/linux.toml` to `~/.config/wordsmith/linux.toml` to customize shortcuts, privacy lists, and per-app packs.
