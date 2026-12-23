## Downloads

| Platform | Asset |
|---|---|
| macOS (universal) | `NEJDownloader-macos.zip` |
| Windows 10 / 11 (64-bit) | `NEJDownloader-windows.zip` |
| Linux (x64 bundle) | `NEJDownloader-linux.tar.gz` |
| Android arm64 (**standalone, permanently signed release**) | `NEJDownloader-android-arm64-release.apk` |
| Android APK SHA-256 checksum | `NEJDownloader-android-arm64-release.apk.sha256` |
| Chrome / Brave / Edge MV3 Extension (optional) | `NEJDownloader-extension.zip` |
| Dependency SBOM inventory (CycloneDX 1.5: Dart + Gradle + embedded) | `nejdownloader-sbom.cdx.json` |

Installation steps are in the [README](https://github.com/frknian/download-manager#quick-install) and security audit details are in [SECURITY_AUDIT.md](https://github.com/frknian/download-manager/blob/main/SECURITY_AUDIT.md).

## What's New in v1.3.0 (NEJDownloader Rebrand, Google Browser, AdBlocker, All-Media Detection & Themes)

- **Rebrand & New Logo (`NEJDownloader`, `1.3.0+2009`):** Original crimson `#D92335` squircle icon with crisp white **NEJ** monogram and downward download arrow across Android, macOS, Windows, Linux, and the MV3 browser extension. Existing app IDs (`dev.dmapp.downloadManager`, `dev.dmapp.download_manager`), local data paths, and permanent RSA 4096 Android signing key are preserved.
- **Pure White / Pure Black / System Theme:** Added Appearance selector (**Sistem / Açık / Koyu**) with pure `#FFFFFF` light mode and pure `#000000` dark mode plus red brand accents.
- **Google Default Built-in Browser (Android WebView):** Smart Google search bar and start page using Android's native Chromium-based WebView (honestly distinct from the Google Chrome app), multi-tab restore, private-tab warning, history/bookmarks, and quick download management.
- **Local User-Controlled AdBlocker:** Zero-dependency local host/path filter blocking known third-party ad and tracker domains with global toggle, per-site exceptions, blocked counter, and protection for first-party media and Google search.
- **All-Media Detection Bottom Sheet:** Detects video, audio, meaningful images (`>=200px`), direct files, and dynamic `fetch`/`XHR` candidates; parses non-DRM HLS (`.m3u8`) and DASH (`.mpd`) manifests by resolution (`1080p`/`720p`/`480p`), shows exact/estimated/unknown sizes, flags separate audio+video streams, safely rejects DRM-encrypted streams, and supports per-item red Download buttons, preview/player, share, bookmark, pause/queue, and multi-select batch queuing.
- **Story Tab Removed:** Removed the Instagram Stories tab and unused story code while keeping legacy `settings.json` migration crash-free.
- **Security Preserved (`v1.2.5` + `v1.3.0`):** `android:allowBackup="false"`, scoped `FileProvider`, cross-origin & `https://`→`http://` credential shedding, pinned `OSV-Scanner v2.8.1` gate, 16KB zipalign/ELF check, permanent NJ Android certificate (`dc6734aca2216a4e62bab9e7f8a93565bb4b57f13503d462029d3e414f716b57`), and hosted Android API 35 `x86_64` clean install/launch smoke.

## Notes

- Desktop binaries are unsigned; see the README for first-launch OS security instructions.
- **License (GPL-3.0):** The Android APK bundles GPL-3.0 `youtubedl-android` (`0.18.1`, Python, yt-dlp, ffmpeg). Source code is available in this repository.
- **Android signing caveat:** Switching from an earlier debug-signed install to the permanent NJ release certificate cannot upgrade in place; back up any needed data before reinstalling.
- Physical Galaxy S25 testing has not been performed in this CI run.
