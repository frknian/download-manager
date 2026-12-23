## Downloads

| Platform | Asset |
|---|---|
| macOS (universal CI build) | `NJDownloaderManager-macos.zip` |
| Windows 10 / 11 (64-bit) | `NJDownloaderManager-windows.zip` |
| Linux (x64 bundle) | `NJDownloaderManager-linux.tar.gz` |
| Android arm64 (**standalone, permanently signed NJ release**) | `NJDownloaderManager-android-arm64-release.apk` |
| Android APK SHA-256 checksum | `NJDownloaderManager-android-arm64-release.apk.sha256` |
| Chrome / Brave / Edge MV3 Extension (optional) | `NJDownloaderManager-extension.zip` |
| Dependency SBOM inventory (CycloneDX 1.5: Dart + Gradle + embedded) | `nj-downloader-manager-sbom.cdx.json` |

Installation steps are in the [README](https://github.com/frknian/download-manager#quick-install) and full security audit details are in [SECURITY_AUDIT.md](https://github.com/frknian/download-manager/blob/main/SECURITY_AUDIT.md).

## What's New in v1.2.5 (Transitive CVE Patches + OSV-Scanner Gate + API 35 Emulator Smoke)

- **Patched 29 Transitive Android Maven CVEs:** Added explicit Gradle dependency constraints & Jackson BOM (`commons-compress:1.28.0`, `commons-io:2.22.0`, `jackson-core:2.23.1`, `jackson-databind:2.23.1`, `guava:33.8.0-android`) to remediate all 29 vulnerabilities caught by pinned `OSV-Scanner v2.8.1` against the CycloneDX 1.5 SBOM (`nj-downloader-manager-sbom.cdx.json`).
- **Pinned Security Scan Gate:** Official `gradle/actions/setup-gradle@v4` (`9.3.1`), CycloneDX 1.5 SBOM covering Dart Pub, Gradle Maven `releaseRuntimeClasspath`, embedded GPL-3.0 `youtubedl-android` (`0.18.1`), and vendored `dtorrent_task_v2`; scanned with **pinned `OSV-Scanner v2.8.1`** (SHA-256 verified before execution).
- **Monotonic `versionCode=2008` (`1.2.5+2008`):** Forward-compatible version numbering above `v1.2.1` (`2004`).
- **Permanent NJ Android Signing Key:** Signed with dedicated RSA 4096-bit NJ release certificate (public SHA-256: `dc6734aca2216a4e62bab9e7f8a93565bb4b57f13503d462029d3e414f716b57`). Note: switching from an earlier debug-signed build to this permanent release key cannot upgrade in place across different certificates; back up any needed data before reinstalling.
- **Android Backup & FileProvider Hardening:** `android:allowBackup="false"`, `file_paths.xml` scoped strictly to `downloads/`, canonical path & `content://` enforcement in `PlatformBridge.kt`, and `MediaStore` display name sanitization.
- **Cross-Origin & Scheme-Downgrade Credential Shedding:** `openUrlFollowingRedirects` strips `Authorization`, `Cookie`, and `Proxy-Authorization` on cross-origin or `https://` → `http://` redirects, rejects non-`http(s)` targets (`file://`), and enforces max 10 hops.
- **Android Verification in CI:** `zipalign -c -P 16 -v 4`, `apksigner verify` (v2 permanent NJ cert), `aapt dump badging`, ELF 16KB alignment check (`0 misaligned`), and clean install & launch smoke on GitHub-hosted Android API 35 x86_64 emulator (separate x86_64 test build from the same commit; **not** physical Galaxy S25 verification).

## Notes

- Desktop binaries are unsigned; see the README for first-launch OS security instructions.
- **License (GPL-3.0):** The Android APK bundles GPL-3.0 `youtubedl-android` (`0.18.1`, Python, yt-dlp, ffmpeg). Source code is available in this repository.
- Physical Galaxy S25 device testing has not been performed in this CI run.
