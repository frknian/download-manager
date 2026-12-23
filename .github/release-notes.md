## Downloads

| Platform | Asset |
|---|---|
| macOS (universal CI build) | `NJDownloaderManager-macos.zip` |
| Windows 10 / 11 (64-bit) | `NJDownloaderManager-windows.zip` |
| Linux (x64 bundle) | `NJDownloaderManager-linux.tar.gz` |
| Android arm64 (**standalone, permanently signed NJ release**) | `NJDownloaderManager-android-arm64-release.apk` |
| Android APK SHA-256 checksum | `NJDownloaderManager-android-arm64-release.apk.sha256` |
| Chrome / Brave / Edge MV3 Extension (optional) | `NJDownloaderManager-extension.zip` |
| Dependency SBOM inventory (Dart + Gradle + embedded) | `nj-downloader-manager-sbom.json` |

Installation steps are in the [README](https://github.com/frknian/download-manager#quick-install) and full security audit details are in [SECURITY_AUDIT.md](https://github.com/frknian/download-manager/blob/main/SECURITY_AUDIT.md).

## What's New in v1.2.3 (Security Hardening + Permanent Release Signing)

- **Permanent NJ Android Signing Key:** Signed with dedicated RSA 4096-bit NJ release certificate (public SHA-256: `dc6734aca2216a4e62bab9e7f8a93565bb4b57f13503d462029d3e414f716b57`). Note: switching from an earlier debug-signed build to this permanent release key cannot upgrade in place across different certificates; back up any needed data before reinstalling.
- **Monotonic `versionCode=2006` (`1.2.3+2006`):** Ensures forward-compatible version numbering above `v1.2.1` (`2004`).
- **Android Backup & FileProvider Hardening:** `android:allowBackup="false"`, `file_paths.xml` scoped strictly to `downloads/`, canonical path & `content://` enforcement in `PlatformBridge.kt`, and `MediaStore` display name sanitization.
- **Cross-Origin & Scheme-Downgrade Credential Shedding:** `openUrlFollowingRedirects` strips `Authorization`, `Cookie`, and `Proxy-Authorization` on cross-origin or `https://` → `http://` redirects, rejects non-`http(s)` targets (`file://`), and enforces max 10 hops.
- **Security Gate Verified in CI:**
  - `OSV-Scanner` on Dart lockfiles + SBOM generation (`nj-downloader-manager-sbom.json`)
  - `zipalign -c -P 16 -v 4`, `apksigner verify` (v2 permanent NJ cert), `aapt dump badging`, ELF 16KB alignment check (`0 misaligned`)
  - Clean install & launch smoke on GitHub-hosted Android API 35 x86_64 emulator (separate x86_64 test build from the same commit; **not** a substitute for physical Galaxy S25 testing)

## Notes

- Desktop binaries are unsigned; see the README for first-launch OS security instructions.
- **License (GPL-3.0):** The Android APK bundles GPL-3.0 `youtubedl-android` (`0.18.1`, Python, yt-dlp, ffmpeg). Source code is available in this repository.
- Physical Galaxy S25 device testing has not been performed in this CI run.
