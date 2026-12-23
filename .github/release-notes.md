## Downloads

| Platform | Asset |
|---|---|
| macOS (Apple Silicon / universal CI build) | `NJDownloaderManager-macos.zip` |
| Windows 10 / 11 (64-bit) | `NJDownloaderManager-windows.zip` |
| Linux (x64 bundle) | `NJDownloaderManager-linux.tar.gz` |
| Chrome / Brave / Edge MV3 Extension (optional) | `NJDownloaderManager-extension.zip` |

Installation steps are in the [README](https://github.com/frknian/download-manager#quick-install).

## What's New in v1.2.1

- **CI Reproducibility:** Pinned GitHub Actions to **Flutter 3.47.9** (matching the verified local toolchain, Dart 3.13.7) after `stable` 3.50.4 introduced `deprecated_member_use` INFO warnings for `package:flutter/material.dart`. No analyzer rules were suppressed and no tests were skipped.
- **v1.2.0 features included:** Red `#D92335` NJ monogram logo & brand, batch URLs, category filters, duplicate-in-queue warnings, extensionless header detection, `GET /status` + `edge-extension://` support, multi-tab Android browser, honest unauthenticated Instagram story check mode, and Linux desktop CI packaging.

## Notes

- Desktop binaries are unsigned; see the README for first-launch OS security instructions.
- Video and MP3 downloads on desktop require `yt-dlp` and `ffmpeg`.
- DRM-protected platforms (Netflix, Disney+, Prime Video, etc.) are explicitly rejected; DRM is never bypassed.
- Android APK is not published from CI because it requires a release signing key and includes GPL-3.0 `youtubedl-android`.
