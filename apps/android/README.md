# Wordsmith for Android

100% local, zero-telemetry Android writing assistant built with **Kotlin + Jetpack Compose + Material 3**.

## Privacy Guarantees
- **Zero `INTERNET` permission** declared in `AndroidManifest.xml` (`0 bytes sent`).
- **Auto-skips password fields** (`isPassword`) and hard-blocks password managers (`1Password`, `Bitwarden`, `KeePass2Android`, `LastPass`, `Dashlane`) and terminals (`Termux`).

## Features
- **4-tab Material 3 UI:** Check & Fix, Rule Packs (11 packs / 5 languages), Custom Dictionary, and Privacy status.
- **System text-selection integration (`ACTION_PROCESS_TEXT` & `ACTION_SEND`):** highlight text in any app and tap **Check with Wordsmith**.
- **Optional AccessibilityService helper:** inspects focused non-password fields on-device.
- **Rust FFI ready:** `WordsmithEngine` loads `libwtw_ffi.so` when built with `scripts/build-android-ffi.sh`, with a compact built-in Kotlin fallback for immediate UI testing.

## Build & Run
```bash
# 1. Optional: build native Rust core for Android (requires cargo-ndk + ANDROID_NDK_HOME)
./scripts/build-android-ffi.sh

# 2. Open apps/android/ in Android Studio (or run with Gradle)
cd apps/android
gradle testDebugUnitTest assembleDebug
```
