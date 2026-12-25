# Wordsmith for iOS & iPadOS

100% local, zero-telemetry iPhone & iPad writing assistant (**SwiftUI**) with an offline keyboard extension scaffold (**`RequestsOpenAccess = false`**).

## Structure
- `Sources/WordsmithiOSCore/` — shared engine, privacy guard, leading-case fixer, and `wtw_lint_auto_language` JSON decoder (unit-tested via SwiftPM on macOS!).
- `Sources/WordsmithiOSApp/` — 4-tab SwiftUI app (**Check**, **Packs**, **Dictionary**, **Privacy**).
- `Sources/WordsmithKeyboard/` — offline `UIInputViewController` suggestion bar (`isSecureTextEntry` auto-pause).

## Build & Test
```bash
# Run core unit tests on macOS (no full Xcode needed)
cd apps/ios
swift test

# Build native Rust XCFramework for iOS device + simulator (requires Xcode)
./scripts/build-ios-ffi.sh
```
Open in Xcode to add the App + Keyboard Extension targets (`RequestsOpenAccess = false` in keyboard `Info.plist`) and link `apps/ios/Frameworks/WtwFFI.xcframework`.
