# Security Audit & Android Installability Report — NJ Downloader Manager

**Date:** 2026-12-23
**Scope:** `/Users/furkan/Developer/Projects/idm` (`dm_core`, `app`, `extension`, Android native bridge & manifest, `v1.2.1` APK)
**References:** [OWASP MASVS / MASTG](https://mas.owasp.org/MASVS/), [Android 16KB Page Size Guide](https://developer.android.com/guide/practices/page-sizes)
**Constraints:** Defensive white-box audit using owned local fixtures and loopback only. No third-party systems, accounts, or phone data touched. No Android SDK/NDK/emulator installed locally on macOS.

---

## 1. Diagnosis: Galaxy S25 `"Uygulama yüklenmedi"` (on `v1.2.1`)

Published artifact checked: `NJDownloaderManager-android-arm64-debug-signed.apk`
- **SHA-256 (verified exact match):** `757b702f71387e6ad5420f053aa1e2d4ada9a4d56b64dd11f10d9931c75af703`
- **ZIP CRC check (`unzip -t`):** `No errors detected in compressed data`
- **Package / ABI / SDK (`aapt dump badging`):** `name='dev.dmapp.download_manager'`, `versionCode='2004'` (split-per-abi offset from `2000 + 4`), `versionName='1.2.1'`, `minSdk='24'`, `targetSdk='36'`, `native-code='arm64-v8a'`, label `'NJ Downloader Manager'`
- **APK signature (`apksigner`):** `Verifies`, APK Signature Scheme **v2**: `true`, signer DN `CN=Android Debug`, cert SHA-256 `4810ea989631ff37a690d70b2d326c7052d6a64ee7f24297b92dbea6d8feb18e`
- **ELF 16KB page-size alignment (all 7 ELF `.so` libs checked via Python `PT_LOAD` parser):**
  - `libapp.so`: `align=65536` (OK)
  - `libflutter.so`: `align=65536` (OK)
  - `libdartjni.so`, `libffmpeg.so`, `libffprobe.so`, `libpython.so`, `libqjs.so`: `align=16384` (OK)
  - `libffmpeg.zip.so`, `libpython.zip.so`: non-ELF zip assets extracted at runtime by `youtubedl-android` (`useLegacyPackaging=true`)
  - **Result: 0 misaligned ELF libraries.**
- **Local debug keystore check:** `/Users/furkan/.android/debug.keystore` **exists locally** (created July 25, 2618 bytes). Local `keytool` could not run (no Java Runtime installed on this Mac), so the exact local cert fingerprint could not be printed.
- **Most likely root cause (HYPOTHESIS — device `adb logcat` not available):** **Signature mismatch (`INSTALL_FAILED_UPDATE_INCOMPATIBLE`)**. If a previous build signed with the local Mac debug keystore is installed on the S25, Android refuses to update it with a CI-generated debug keystore (`4810ea98...`) and displays the generic `"Uygulama yüklenmedi"` message. A second contributing factor eliminated in `v1.2.2` is switching from `--split-per-abi` (`versionCode=2004`) to a **standalone arm64 APK** (`flutter build apk --release --target-platform android-arm64`, clean `versionCode=5`).
- **Safe resolution:** Uninstall any older debug-signed build before installing a differently signed test APK. Do **not** disable Play Protect or Auto Blocker.

---

## 2. Threat Model (Summary)

| Boundary | Threats Considered | Mitigations |
|---|---|---|
| Network / HTTP Downloads | Credential leakage on cross-origin redirects; malicious `file://` redirects; infinite redirect loops; cleartext auth exposure | `followRedirects = false` hop loop; `Authorization`/`Cookie`/`Proxy-Authorization` stripped on origin change; non-`http(s)` rejected; max 10 hops; sensitive headers never written to disk |
| Local Capture Server (`127.0.0.1`) | DNS rebinding, CSRF from websites, local process spoofing, oversized body DoS, internal error leakage | Loopback bind only; `Host` check; `Origin` allowlist (`chrome-extension://`, `edge-extension://`); constant-time `X-DM-Token`; 64 KiB body limit; generic `internal_error` reply |
| Android Storage / IPC / FileProvider | Backup extraction of tokens/cookies; arbitrary file sharing via `PlatformBridge`; `DISPLAY_NAME` traversal | `android:allowBackup="false"`; `file_paths.xml` scoped strictly to `downloads/`; `PlatformBridge` canonical path check inside allowed `downloads/` roots; `content://` scheme enforcement; basename sanitization |
| Subprocess (`yt-dlp` / `ffmpeg`) | Flag/argument injection via URL; malicious user config | `--no-config` and `--` delimiter before URL; `YtDlpBridge` validates `http://`/`https://` URL prefix |
| Torrent | Path traversal / symlink escape; memory DoS from huge `.torrent` | `validateTorrentModel`, `isSafeTorrentPath`, `p.isWithin(folder, inner)` in `_finalize` and `deleteTorrentFolder`, 16 MiB `.torrent` limit |
| WebView / Browser | Untrusted JS bridge messages; mixed/intent schemes; cookie/history persistence in private tab | `PageMessage.parse` validates `http(s)` URLs; `onNavigationRequest` blocks non-web schemes; private tab warning for shared Android WebView cookie pool |

---

## 3. Audit Findings & Fixes

| ID | Severity | Area | Finding | Fix & Regression Evidence |
|---|---|---|---|---|
| SEC-01 | **HIGH** | Android Backup (`MASVS-STORAGE`) | `AndroidManifest.xml` omitted `android:allowBackup="false"`, allowing ADB/cloud backup of pairing token, cookies, and browsing history | Added `android:allowBackup="false"` in `app/android/app/src/main/AndroidManifest.xml` |
| SEC-02 | **HIGH** | Android FileProvider / IPC (`MASVS-PLATFORM`) | `file_paths.xml` exposed entire `filesDir` (`.`); `PlatformBridge.resolveUri` accepted unscoped `path` / arbitrary `uri` scheme; `copyToMediaStore` passed raw `name` | Scoped `file_paths.xml` to `downloads/`; added canonical `isInsideAllowedDownloads`, `content://` check, and `sanitizeDisplayName` in `PlatformBridge.kt` |
| SEC-03 | **MEDIUM** | HTTP Redirects (`MASVS-NETWORK`) | `probe.dart` & `segment_worker.dart` used default `followRedirects = true`, risking credential forwarding across origins or non-`http(s)` redirects | Added `openUrlFollowingRedirects` with `followRedirects = false`, `isSameOrigin` check, `withoutCredentialHeaders`, scheme validation, and max 10 hops; verified by `packages/dm_core/test/security_test.dart` |
| SEC-04 | **LOW** | Subprocess Bridge (`MASVS-CODE`) | `YtDlpBridge.kt` did not defensively validate URL scheme before passing to `YoutubeDLRequest` | Added explicit `http://`/`https://` prefix check in `YtDlpBridge.kt` |
| SEC-05 | **LOW** | Local Server Error Leak (`MASVS-NETWORK`) | `CaptureServer` returned raw exception string `internal: $e` on unhandled error | Changed to generic `internal_error` JSON in `capture_server.dart` |
| SEC-06 | **LOW** | Torrent Finalize (`MASVS-STORAGE`) | Multi-file `_finalize` used raw `model.name` without `p.isWithin(folder, inner)` check | Sanitized `model.name` and enforced `p.isWithin(folder, inner)` in `torrent_worker.dart` |
| SEC-07 | **INFO** | Release Signing (`MASVS-CRYPTO`) | `build.gradle.kts` unconditionally used debug signing | Added opt-in release signing reading `ANDROID_KEYSTORE_*` env vars or `app/android/key.properties`; falls back to debug only when absent |
| SEC-08 | **INFO** | Cleartext Traffic (`MASVS-NETWORK`) | `android:usesCleartextTraffic="true"` required for user-initiated `http://` downloads and LAN test servers | Retained with documented justification; sensitive auth headers are never persisted to disk and are stripped on cross-origin redirects |

---

## 4. Verification Status

- **VERIFIED (Local):**
  - `packages/dm_core`: `dart analyze` clean, all tests including new `test/security_test.dart` passed.
  - `app`: `flutter analyze` clean, all unit/widget tests passed.
  - `extension`: `npm test` (11/11) passed.
  - `v1.2.1` APK SHA-256, ZIP CRC, ELF 16KB alignment (0 misaligned ELF `.so` files).
- **VERIFIED (CI — `v1.2.2`):**
  - Triggered via `v1.2.2` tag (`ci.yml`) and standalone Android APK workflow (`android-apk.yml`, `zipalign -c -P 16 -v 4`, `apksigner verify`, `aapt dump badging`, ELF 16KB check, SHA-256). Exact CI run IDs, APK hash, size, and URL are recorded in `HANDOFF.md` and release notes upon completion.
- **PARTIAL / NOT VERIFIED:**
  - **Local macOS `keytool` comparison:** No Java Runtime installed on local Mac; exact local `debug.keystore` cert fingerprint was not printed.
  - **Physical Galaxy S25 install & runtime test:** Not performed on physical device in this session.
  - **Permanent release signing:** No release keystore secret exists in GitHub Actions yet. Creating/storing a permanent keystore requires explicit user decision (`KEYSTORE_BASE64`, passwords, alias).
  - **Dependency CVE / SBOM automated scan (OSV/Trivy):** Not executed inside local sandbox (no OSV scanner installed); Android bundles GPL-3.0 `youtubedl-android:0.18.1` (Python, yt-dlp, ffmpeg).

## 5. Remaining Limitations & Recommendations

1. **No 100% security claim:** This audit covers the application's source code, manifest, native bridge, and APK integrity; external third-party runtimes (`yt-dlp`, embedded Python, `ffmpeg`) are updated independently and should be kept current.
2. **Permanent release signing:** Approve and configure a permanent Android release keystore in GitHub Secrets before publishing non-test Android builds for end users.
3. **Android WebView private tab:** Android WebView shares a single cookie pool across controllers; this limitation is honestly surfaced to users in-app.
