# Wordsmith — Hosting & Release Guide

Concise runbook for publishing the static website (`dist/website/`) and signing macOS / Windows release artifacts.

---

## 1. Website Hosting (`dist/website/`)

[`.github/workflows/website.yml`](../.github/workflows/website.yml) runs `./scripts/build-website.sh` on every `main` web/pack change and on every published GitHub Release, producing a `~77 KB` self-contained bundle with:
- `index.html` — showcase site
- `app/index.html` — full web app shell (live rewrites require a local `docker compose up` backend)
- `packs.json` — snapshot of all `11` embedded packs (`59` rules)
- `release.json` — version, commit SHA, release tag/URL, and measured benchmarks

### Option A — GitHub Pages *(built into `website.yml`)*
1. Go to **Settings → Pages → Build and deployment → Source: GitHub Actions**.
2. Push to `main` (or publish a Release) to trigger deployment.
3. *Private repo note:* GitHub Pages on private repos requires **GitHub Pro / Team / Enterprise**.

### Option B — Cloudflare Pages *(great free option for private repos)*
```bash
./scripts/build-website.sh
npx wrangler pages deploy dist/website --project-name wordsmith
```
Or download the `website-dist` artifact from the latest `Website` workflow run and upload it in the Cloudflare Pages dashboard.

### Option C — Vercel
```bash
./scripts/build-website.sh
npx vercel --prod dist/website
```

---

## 2. macOS Signing, Notarization & Homebrew

Local unsigned preview builds work via `./scripts/run-macos.sh`. For distribution outside your Mac:

1. Build & sign the `.app` bundle (uses your **Developer ID Application** identity):
   ```bash
   CODESIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" ./scripts/package-macos.sh
   ```
2. Zip, notarize, and staple:
   ```bash
   ditto -c -k --keepParent dist/Wordsmith.app dist/Wordsmith-v0.1.0-macOS.zip
   xcrun notarytool submit dist/Wordsmith-v0.1.0-macOS.zip --keychain-profile "wordsmith-notary" --wait
   xcrun stapler staple dist/Wordsmith.app
   ```
3. Upload the signed zip to a GitHub Release tagged `v0.1.0`, compute `shasum -a 256`, and update [packaging/homebrew/wordsmith.rb](../packaging/homebrew/wordsmith.rb).

---

## 3. Windows 11 Release *(after `windows-latest` CI passes)*

1. Run on Windows 11:
   ```powershell
   $env:WTW_SIGN_PFX = "C:\path\to\codesign.pfx"
   $env:WTW_SIGN_PASSWORD = "<password>"
   ./scripts/package-windows.ps1 -Platform x64 -Version 0.1.0
   ```
2. Upload the signed MSIX to the GitHub Release and fill `InstallerUrl`, `InstallerSha256`, and `SignatureSha256` in [packaging/winget/wordsmith.yaml](../packaging/winget/wordsmith.yaml).
