# Wordsmith for Windows 11 (`apps/windows`)

Scaffolded implementation for **Phase 8 — Windows 11 Support**, sharing the exact same Rust core (`wtw-core`) and C ABI (`wtw_ffi.dll`) as macOS.

## Structure
- `config/windows.toml` — Default Windows 11 privacy tiers, shortcuts (`Ctrl+Space`, `Ctrl+Shift+K`), and process routing.
- `src/Wordsmith.Core/` — Platform-independent testable .NET 8 library:
  - `WtwFFIBridge.cs` (P/Invoke wrapper matching `crates/wtw-ffi/include/wtw_ffi.h`)
  - `ProcessPrivacyGuard.cs` (`IsPassword`, hard-blocked password managers, shielded terminals)
  - `UIAutomationMonitor.cs` (debounced zero-keylogger monitor gating reads on privacy checks)
  - `TextReplacementEngine.cs` (`ValuePattern.SetValue` primary + clipboard-preserving `SendInput` fallback + stale-text guard)
  - `WindowsHardwareDetector.cs` (`CUDA` → `Vulkan` → `CPU` profile detection)
- `src/Wordsmith.App/` — WinUI 3 (`net8.0-windows10.0.22621.0`) shell:
  - `NativeUIAutomationAdapter.cs` (`IUIAutomation` adapter)
  - `NativeTextReplacementBackend.cs` (`ValuePattern` + Win32 `SendInput`)
  - `Win32OverlayStyles.cs` (`WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW | WS_EX_TOPMOST | WS_EX_TRANSPARENT`)
  - `TrayHost.cs` (tray controller contract)
  - `OverlayWindow.xaml` / `SettingsWindow.xaml` (6-tab Settings shell)
- `tests/Wordsmith.Core.Tests/` — xUnit test suite covering privacy guard, replacement safety, and hardware detection.

## Verification Status (Honest Limits)
- **Verified locally (macOS):** `crates/wtw-core/tests/windows_config_tests.rs` passes (`windows.toml` matches `MacosConfig::windows_default()` and enforces `HardBlocked`, `ShieldedPaused`, and process routing).
- **Pending Windows 11 / `windows-latest` CI:** Compiling `wtw_ffi.dll`, running `dotnet test`, building the WinUI 3 shell, manual testing against [docs/QA_MATRIX_WINDOWS.md](../../docs/QA_MATRIX_WINDOWS.md), Authenticode signing, and generating the signed MSIX.

## Build on Windows 11
```powershell
./scripts/build-windows-ffi.ps1
dotnet test apps/windows/tests/Wordsmith.Core.Tests/Wordsmith.Core.Tests.csproj -c Release
./scripts/package-windows.ps1 -Platform x64
```
