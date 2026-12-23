#!/usr/bin/env pwsh
<#
.SYNOPSIS
  Packages Wordsmith for Windows 11: builds `wtw_ffi.dll`, publishes `Wordsmith.App`,
  optionally Authenticode-signs binaries, and invokes MSIX packaging when Windows SDK
  MakeAppx.exe is available.

.ENV
  WTW_SIGN_PFX       Optional path to code-signing .pfx certificate
  WTW_SIGN_PASSWORD  Optional password for WTW_SIGN_PFX
  WTW_TIMESTAMP_URL  Optional RFC 3161 timestamp server URL
#>
[CmdletBinding()]
param(
    [ValidateSet("x64", "ARM64")]
    [string]$Platform = "x64",
    [string]$Version = "0.1.0"
)

$ErrorActionPreference = "Stop"
$RepoRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
$RustTarget = if ($Platform -eq "ARM64") { "aarch64-pc-windows-msvc" } else { "x86_64-pc-windows-msvc" }
$Rid = if ($Platform -eq "ARM64") { "win-arm64" } else { "win-x64" }
$OutDir = Join-Path $RepoRoot "dist/windows-$Platform"

Write-Host "1/4 Building wtw_ffi.dll ($RustTarget)..." -ForegroundColor Cyan
& (Join-Path $PSScriptRoot "build-windows-ffi.ps1") -Target $RustTarget -Profile release

Write-Host "2/4 Publishing Wordsmith.App ($Platform / $Rid)..." -ForegroundColor Cyan
$Csproj = Join-Path $RepoRoot "apps/windows/src/Wordsmith.App/Wordsmith.App.csproj"
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
dotnet publish $Csproj -c Release -p:Platform=$Platform -r $Rid --self-contained true -o $OutDir
if ($LASTEXITCODE -ne 0) {
    throw "dotnet publish failed with exit code $LASTEXITCODE"
}

Write-Host "3/4 Optional Authenticode signing..." -ForegroundColor Cyan
$Pfx = $env:WTW_SIGN_PFX
if ($Pfx -and (Test-Path $Pfx)) {
    $Ts = if ($env:WTW_TIMESTAMP_URL) { $env:WTW_TIMESTAMP_URL } else { "http://timestamp.digicert.com" }
    $Targets = Get-ChildItem -Path $OutDir -Include "*.exe", "wtw_ffi.dll" -Recurse
    foreach ($File in $Targets) {
        signtool sign /f $Pfx /p $env:WTW_SIGN_PASSWORD /fd SHA256 /tr $Ts /td SHA256 $File.FullName
        if ($LASTEXITCODE -ne 0) {
            throw "signtool failed for $($File.FullName)"
        }
    }
    Write-Host "Signed $($Targets.Count) binaries." -ForegroundColor Green
} else {
    Write-Host "WTW_SIGN_PFX not set — skipping Authenticode signing (unsigned local build)." -ForegroundColor Yellow
}

Write-Host "4/4 Checking MSIX tooling..." -ForegroundColor Cyan
if (Get-Command MakeAppx.exe -ErrorAction SilentlyContinue) {
    $MsixPath = Join-Path $RepoRoot "dist/Wordsmith-$Version-$Platform.msix"
    Write-Host "MakeAppx.exe found — ready to pack MSIX to $MsixPath (add AppxManifest.xml for store/sideload)." -ForegroundColor Green
} else {
    Write-Host "MakeAppx.exe not found — portable folder published at $OutDir" -ForegroundColor Yellow
}
