# Wordsmith — Android Emulator QA Matrix

Manual testing plan for verifying `Wordsmith-android.apk` on an Android emulator before `v1.0.0`.

> **Preview note:** Current CI/Release builds use `app-debug.apk` with the compact Kotlin fallback rules until `libwtw_ffi.so` + `libwtw_jni.so` are compiled with `scripts/build-android-ffi.sh`.

---

## 1. Emulator Setup

1. Open **Android Studio → Device Manager → Create Device**.
2. Select **Pixel 8** (or any phone profile) with **API 35 (Android 15)** — `Google APIs` system image (`x86_64` or `arm64-v8a` matching your host).
3. Boot the emulator and verify `adb` sees it:
   ```bash
   adb devices
   ```
4. Install the APK (from GitHub Releases `v0.1.2+` or a local build):
   ```bash
   adb install -r Wordsmith-android.apk
   ```
   *(If updating from an older build with a different key: `adb uninstall dev.wordsmith.android` first.)*

---

## 2. Launcher Icon & Cold Launch

| # | Check | Expected Result | Status |
| :--- | :--- | :--- | :---: |
| 2.1 | Home screen / app drawer icon | Indigo (`#4F46E5`) adaptive square/circle icon with white **`W`** and bottom-right emerald dot; label **`Wordsmith`** | [ ] |
| 2.2 | Cold launch | Opens cleanly in < 2s with zero crash; top bar shows **`Wordsmith`** + **`● Local · 0 bytes`** | [ ] |
| 2.3 | Dark / Light & screen rotation | Readable text and no clipped inputs or buttons after rotating | [ ] |

---

## 3. Core 4-Tab Functional Tests

### Tab 1 — Check
| # | Input / Action | Expected Result | Status |
| :--- | :--- | :--- | :---: |
| 3.1 | Default sample text | Shows **2 issue(s) found**: `we has → we have` (`GRM-0142`) and `very very → extremely` (`CLR-0310`) | [ ] |
| 3.2 | Tap single **Fix** button | Replaces only that issue; count drops from 2 → 1 | [ ] |
| 3.3 | Paste `"We has teh calender ready."` → tap **Fix All** | Output becomes **`"We have the calendar ready."`** (capital `W` preserved); count drops to 0 | [ ] |
| 3.4 | Clear text completely | Shows `0 issue(s) found`, **Fix All** button disabled | [ ] |

### Tab 2 — Packs
| # | Check | Expected Result | Status |
| :--- | :--- | :--- | :---: |
| 3.5 | Open **Packs** tab | Lists all 11 packs across 5 languages (`en`, `es`, `zh`, `hi`, `fr`) | [ ] |

### Tab 3 — Dictionary
| # | Check | Expected Result | Status |
| :--- | :--- | :--- | :---: |
| 3.6 | Add `"teh"` to Dictionary, return to **Check** and type `"teh"` | Not flagged while `"teh"` is protected | [ ] |
| 3.7 | Remove `"teh"` from Dictionary, return to **Check** | `"teh"` is flagged again (`teh → the`) | [ ] |

### Tab 4 — Privacy
| # | Check | Expected Result | Status |
| :--- | :--- | :--- | :---: |
| 3.8 | Open **Privacy** tab | Shows **Zero INTERNET Permission** banner, current engine mode (`Built-in Kotlin fallback` or `Native Rust`), and hard-blocked app list | [ ] |

---

## 4. Cross-App Integration (`ShareCheckActivity`)

| # | Check | Expected Result | Status |
| :--- | :--- | :--- | :---: |
| 4.1 | `ACTION_PROCESS_TEXT`: Type `"We has a bug"` in **Messages** / **Keep** / **Chrome** text box → select text → tap **⋮ → Check with Wordsmith** | Opens Wordsmith checker prefilled with `"We has a bug"`, shows `1 issue(s) found` | [ ] |
| 4.2 | Tap **Fix All** → **Replace** | Returns to host app and replaces selected text with **`"We have a bug"`** | [ ] |
| 4.3 | `ACTION_SEND`: Share text from any app → choose **Wordsmith** | Opens checker with shared text (read-only: shows **Fix All** + **Close**) | [ ] |

---

## 5. Privacy & Security Verification (via `adb`)

Run from Terminal while the app is installed:

```bash
# 1. Confirm ZERO INTERNET permission is declared/granted
adb shell dumpsys package dev.wordsmith.android | grep -i "internet" || echo "PASS: No INTERNET permission"

# 2. Confirm backup is disabled (android:allowBackup=false)
adb shell dumpsys package dev.wordsmith.android | grep -i "ALLOW_BACKUP" || echo "PASS: allowBackup=false"

# 3. Confirm no crash logs during smoke test
adb logcat -d -s AndroidRuntime:E
```

| # | Check | Expected Result | Status |
| :--- | :--- | :--- | :---: |
| 5.1 | `dumpsys` network permission check | **No** `android.permission.INTERNET` | [ ] |
| 5.2 | Password field test (optional Accessibility) | Enabling Wordsmith Accessibility in **Settings → Accessibility**, then typing in a password field emits zero processing/crashes | [ ] |
| 5.3 | Airplane mode test | App launches, checks text, and replaces via `PROCESS_TEXT` identically with Airplane Mode **ON** | [ ] |
| 5.4 | Crash check (`logcat`) | Zero `AndroidRuntime:E` crashes | [ ] |

---

## 6. Sideloading / Play Protect Note

On physical Android 13–15+ phones, Google Play Protect may warn or block sideloaded debug APKs that declare `BIND_ACCESSIBILITY_SERVICE`.

- **Emulator:** Installs cleanly via `adb install -r Wordsmith-android.apk`.
- **Physical phones:** For zero-warning sideloading before Google Play review, remove `WordsmithAccessibilityService` from `AndroidManifest.xml` (or sign with a release keystore + move Accessibility to an optional flavor).

---

## 7. Quick Checklist Before `v1.0.0`
- [ ] All sections 2–5 pass on API 35 emulator
- [ ] Decide whether to keep or remove `WordsmithAccessibilityService` for sideloaded APK
- [ ] Compile & bundle `libwtw_ffi.so` + `libwtw_jni.so` (`scripts/build-android-ffi.sh`) for full 59-rule Rust parity
- [ ] Sign release APK/AAB with production keystore
