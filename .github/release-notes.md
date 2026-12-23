## Downloads

| Platform | Asset |
|---|---|
| macOS (universal CI build) | `NJDownloaderManager-macos.zip` |
| Windows 10 / 11 (64-bit) | `NJDownloaderManager-windows.zip` |
| Linux (x64 bundle) | `NJDownloaderManager-linux.tar.gz` |
| Android arm64 (**standalone, test/sideload debug-signed**) | `NJDownloaderManager-android-arm64-standalone-debug-signed.apk` |
| Android APK SHA-256 checksum | `NJDownloaderManager-android-arm64-standalone-debug-signed.apk.sha256` |
| Chrome / Brave / Edge MV3 Extension (optional) | `NJDownloaderManager-extension.zip` |

Installation steps are in the [README](https://github.com/frknian/download-manager#quick-install) and security details are in [SECURITY_AUDIT.md](https://github.com/frknian/download-manager/blob/main/SECURITY_AUDIT.md).

## What's New in v1.2.2 (Security Hardening)

- **Android Backup & FileProvider Hardening:** Added `android:allowBackup="false"`, scoped `file_paths.xml` strictly to `downloads/`, validated canonical paths inside `downloads/` and `content://` URI schemes in `PlatformBridge.kt`, and sanitized `MediaStore` display names.
- **Cross-Origin Redirect Credential Shedding:** Replaced implicit `followRedirects = true` with explicit `openUrlFollowingRedirects` in `dm_core` (`probe.dart`, `segment_worker.dart`), stripping `Authorization`, `Cookie`, and `Proxy-Authorization` headers on cross-origin redirects, rejecting non-`http(s)` targets (e.g. `file://`), and limiting redirects to 10 hops.
- **Defense-in-Depth:** Validated `http://`/`https://` URLs in `YtDlpBridge.kt`, prevented raw exception leaks in `CaptureServer`, enforced `p.isWithin(folder, inner)` in multi-file torrent finalization, and added opt-in release keystore signing support in `app/android/app/build.gradle.kts`.
- **Standalone Android arm64 APK:** Built without `--split-per-abi` (clean `versionCode=5`), verified with `zipalign -c -P 16 -v 4`, `apksigner`, `aapt`, and ELF 16KB alignment checks on GitHub-hosted `ubuntu-latest` (`Flutter 3.47.9`, Java 17).
- **Regression Tests:** Added `packages/dm_core/test/security_test.dart` (152/152 `dm_core`, 35/35 `app`, 11/11 `extension`).

## Notes & Installing on Android

- **Debug-signed APK notice:** If an older build signed with a different keystore (e.g., local debug key) is already installed on your phone, Android will show `"App not installed"` due to signature mismatch. Uninstall the old build first before installing this test/sideload APK. Do **not** disable Play Protect or Auto Blocker.
- **License (GPL-3.0):** The Android APK bundles GPL-3.0 `youtubedl-android` (`0.18.1`, Python, yt-dlp, ffmpeg). Source code is available in this repository.
- Physical Galaxy S25 runtime testing and permanent release keystore signing are not yet configured.
