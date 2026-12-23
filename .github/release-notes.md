## Downloads

| Platform | Asset |
|---|---|
| macOS (universal CI build) | `NJDownloaderManager-macos.zip` (20.7 MB) |
| Windows 10 / 11 (64-bit) | `NJDownloaderManager-windows.zip` (13.5 MB) |
| Linux (x64 bundle) | `NJDownloaderManager-linux.tar.gz` (10.8 MB) |
| Android arm64 (**test/sideload, debug-signed**) | `NJDownloaderManager-android-arm64-debug-signed.apk` (64.3 MB) |
| Android APK SHA-256 checksum | `NJDownloaderManager-android-arm64-debug-signed.apk.sha256` |
| Chrome / Brave / Edge MV3 Extension (optional) | `NJDownloaderManager-extension.zip` (28.7 KB) |

Installation steps are in the [README](https://github.com/frknian/download-manager#quick-install).

## Android APK Details & Signing Notice

- **Package:** `dev.dmapp.download_manager` (`versionName='1.2.1'`, `versionCode='2004'`, `minSdk=24`, `targetSdk=36`, `native-code='arm64-v8a'`, label `'NJ Downloader Manager'`)
- **Verified:** `apksigner verify` (APK Signature Scheme v2: `true`), `aapt dump badging`, `flutter analyze`, `flutter test`.
- **SHA-256:** `757b702f71387e6ad5420f053aa1e2d4ada9a4d56b64dd11f10d9931c75af703`
- **Debug-signed (test/sideload only):** No permanent release keystore is configured in GitHub secrets yet. Future builds signed with a permanent release key will require uninstalling this debug-signed APK first (signature mismatch).
- **Physical device status:** Not tested on a physical Galaxy S25 in this run; built and verified on GitHub-hosted `ubuntu-latest` (`Flutter 3.47.9`, Java 17).
- **License (GPL-3.0):** The Android APK bundles GPL-3.0 `youtubedl-android` (`0.18.1`, Python, yt-dlp, ffmpeg), so the distributed APK is subject to GPL-3.0 terms. Source code is available in this repository.

## What's New in v1.2.1

- **CI Reproducibility:** Pinned GitHub Actions to **Flutter 3.47.9** (matching the verified local toolchain, Dart 3.13.7) after `stable` 3.50.4 introduced `deprecated_member_use` INFO warnings for `package:flutter/material.dart`. No analyzer rules were suppressed and no tests were skipped.
- **v1.2.0 features included:** Red `#D92335` NJ monogram logo & brand, batch URLs, category filters, duplicate-in-queue warnings, extensionless header detection, `GET /status` + `edge-extension://` support, multi-tab Android browser, honest unauthenticated Instagram story check mode, and Linux desktop CI packaging.

## Notes

- Desktop binaries are unsigned; see the README for first-launch OS security instructions.
- Video and MP3 downloads on desktop require `yt-dlp` and `ffmpeg`.
- DRM-protected platforms (Netflix, Disney+, Prime Video, etc.) are explicitly rejected; DRM is never bypassed.
- Windows and Linux artifacts are CI-built (Windows smoke test passed on runner); live GUI interaction was not tested in this run.
