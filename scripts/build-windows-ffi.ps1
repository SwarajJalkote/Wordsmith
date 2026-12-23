#!/usr/bin/env pwsh
<#
.SYNOPSIS
  Builds the Wordsmith Rust C ABI dynamic library (`wtw_ffi.dll` / `wtw_ffi.dll.lib`)
  and copies the header into `apps/windows/native/` for WinUI 3 / .NET 8 P/Invoke.

.PARAMETER Target
  Rust target triple (default: x86_64-pc-windows-msvc). Use aarch64-pc-windows-msvc for ARM64.

.PARAMETER Profile
  Cargo build profile: release (default) or debug.
#>
[CmdletBinding()]
param(
    [string]$Target = "x86_64-pc-windows-msvc",
    [ValidateSet("release", "debug")]
    [string]$Profile = "release"
)

$ErrorActionPreference = "Stop"
$RepoRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
$OutDir = Join-Path $RepoRoot "apps/windows/native/$Target"
$HeaderSrc = Join-Path $RepoRoot "crates/wtw-ffi/include/wtw_ffi.h"

Write-Host "Building wtw-ffi for $Target ($Profile)..." -ForegroundColor Cyan
$CargoArgs = @("build", "-p", "wtw-ffi", "--target", $Target)
if ($Profile -eq "release") {
    $CargoArgs += "--release"
}

Push-Location $RepoRoot
try {
    cargo @CargoArgs
    if ($LASTEXITCODE -ne 0) {
        throw "cargo build failed with exit code $LASTEXITCODE"
    }
} finally {
    Pop-Location
}

$BuildDir = Join-Path $RepoRoot "target/$Target/$Profile"
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

foreach ($File in @("wtw_ffi.dll", "wtw_ffi.dll.lib", "wtw_ffi.pdb")) {
    $Src = Join-Path $BuildDir $File
    if (Test-Path $Src) {
        Copy-Item -Force -Path $Src -Destination (Join-Path $OutDir $File)
    }
}
Copy-Item -Force -Path $HeaderSrc -Destination (Join-Path $OutDir "wtw_ffi.h")

Write-Host "Artifacts written to: $OutDir" -ForegroundColor Green
Get-ChildItem $OutDir | Select-Object Name, Length | Format-Table -AutoSize
