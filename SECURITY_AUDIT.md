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
- **Package / ABI / SDK (`aapt dump badging`):** `name='dev.dmapp.download_manager'`, `versionCode='2004'` (split-per-abi offset `2000 + 4`), `versionName='1.2.1'`, `minSdk='24'`, `targetSdk='36'`, `native-code='arm64-v8a'`, label `'NJ Downloader Manager'`
- **ELF 16KB page-size alignment (all 7 ELF `.so` libs checked via Python `PT_LOAD` parser):**
  - `libapp.so`, `libflutter.so`: `align=65536` (OK)
  - `libdartjni.so`, `libffmpeg.so`, `libffprobe.so`, `libpython.so`, `libqjs.so`: `align=16384` (OK)
  - `libffmpeg.zip.so`, `libpython.zip.so`: non-ELF zip assets extracted at runtime by `youtubedl-android` (`useLegacyPackaging=true`)
  - **Result: 0 misaligned ELF libraries.**
- **Signature certificate comparison (VERIFIED using `/opt/homebrew/opt/openjdk/bin/keytool`):**
  - **Local Mac `~/.android/debug.keystore` SHA-256:** `39:40:67:8E:74:5D:00:0E:A7:0B:8B:81:D0:BE:46:0C:9C:F6:47:87:8A:5B:4B:2D:14:75:A5:C5:1B:C9:8E:6A`
  - **GitHub CI `v1.2.1` debug APK SHA-256:** `48:10:EA:98:96:31:FF:37:A6:90:D7:0B:2D:32:6C:70:52:D6:A6:4E:E7:F2:42:97:B9:2D:BE:A6:D8:FE:B1:8E`
  - **Finding:** **Different certificates confirmed.** Any device with a prior local debug-signed build installed will reject the CI debug APK with `INSTALL_FAILED_UPDATE_INCOMPATIBLE` (displayed generically as `"Uygulama yüklenmedi"`). Without device `adb logcat`, exact device-side confirmation remains pending.
- **Monotonic `versionCode` fix:** Because `v1.2.1` split APK used `versionCode=2004`, standalone `1.2.2+5` (`versionCode=5`) would cause a version downgrade (`INSTALL_FAILED_VERSION_DOWNGRADE`). Updated `app/pubspec.yaml` to **`1.2.2+2005`** (`versionCode > 2004`) for forward monotonic upgrades.
- **User data safety:** Do **not** automatically uninstall or delete existing app data on signature mismatch without first backing up any desired downloads/history. Do **not** disable Play Protect or Auto Blocker.

---

## 2. Permanent Release Signing Status

- **Dedicated NJ keystore created (with explicit user approval):**
  - Location: `~/.config/nj-downloader-signing/nj-downloader-release.jks` (`0700` dir, `0600` file, PKCS12, RSA 4096-bit, valid until 2054-05-10)
  - Alias: `nj_release`
  - **Public Certificate SHA-256:** `DC:67:34:AC:A2:21:6A:4E:62:BA:B9:E7:F8:A9:35:65:BB:4B:57:F1:35:03:D4:62:02:9D:3E:41:4F:71:6B:57`
- **Encrypted GitHub Secrets (ONLY on `frknian/download-manager`):** `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` (verified via `gh secret list`; values never printed/logged/committed).
- **Backup encryption caveat (HONEST DISCLOSURE):** `recovery.txt` (`0600`) currently sits next to the keystore inside `~/.config/nj-downloader-signing/`. **macOS FileVault is confirmed `On`** (full-disk encryption at rest), **but** `0600` plaintext file storage beside the keystore is **not** standalone encrypted backup software. Recommended user step: copy the keystore + password into a password manager or encrypted disk image and delete the plaintext `recovery.txt` afterwards.
- **Compatibility caveat:** Switching from either debug keystore to the permanent NJ release key is a certificate change — Android cannot upgrade in place across different signing certificates.

---

## 3. Audit Findings & Fixes

| ID | Severity | Area | Finding | Fix & Regression Evidence |
|---|---|---|---|---|
| SEC-01 | **HIGH** | Android Backup (`MASVS-STORAGE`) | `AndroidManifest.xml` omitted `android:allowBackup="false"`, allowing ADB/cloud backup of pairing token, cookies, and history | Added `android:allowBackup="false"` in `app/android/app/src/main/AndroidManifest.xml` |
| SEC-02 | **HIGH** | Android FileProvider / IPC (`MASVS-PLATFORM`) | `file_paths.xml` exposed entire `filesDir` (`.`); `PlatformBridge.resolveUri` accepted unscoped `path` / arbitrary `uri` scheme; `copyToMediaStore` passed raw `name` | Scoped `file_paths.xml` to `downloads/`; added canonical `isInsideAllowedDownloads`, `content://` check, and `sanitizeDisplayName` in `PlatformBridge.kt` |
| SEC-03 | **MEDIUM** | HTTP Redirects & Downgrade (`MASVS-NETWORK`) | `probe.dart` & `segment_worker.dart` used default `followRedirects = true`, risking credential forwarding across origins or `https://` → `http://` downgrade | Added `openUrlFollowingRedirects` with `followRedirects = false`, `isSameOrigin` check (scheme+host+port), `withoutCredentialHeaders`, scheme validation, and max 10 hops; verified by `packages/dm_core/test/security_test.dart` |
| SEC-04 | **MEDIUM** | Version Code Regression | Switching from `--split-per-abi` (`2004`) to standalone `+5` would trigger `INSTALL_FAILED_VERSION_DOWNGRADE` | Bumped `app/pubspec.yaml` to **`1.2.2+2005`** (monotonic `> 2004`) |
| SEC-05 | **LOW** | Subprocess Bridge (`MASVS-CODE`) | `YtDlpBridge.kt` did not defensively validate URL scheme before passing to `YoutubeDLRequest` | Added explicit `http://`/`https://` prefix check in `YtDlpBridge.kt` |
| SEC-06 | **LOW** | Local Server Error Leak (`MASVS-NETWORK`) | `CaptureServer` returned raw exception string `internal: $e` | Changed to generic `internal_error` JSON in `capture_server.dart` |
| SEC-07 | **LOW** | Torrent Finalize (`MASVS-STORAGE`) | Multi-file `_finalize` used raw `model.name` without `p.isWithin(folder, inner)` check | Sanitized `model.name` and enforced `p.isWithin(folder, inner)` in `torrent_worker.dart` |
| SEC-08 | **INFO** | Release Signing (`MASVS-CRYPTO`) | `build.gradle.kts` unconditionally used debug signing | Added opt-in release signing via env vars / `key.properties`; CI workflow enforces permanent NJ cert fingerprint and deletes temp keystore in `if: always()` |
| SEC-09 | **INFO** | Cleartext Traffic (`MASVS-NETWORK`) | `android:usesCleartextTraffic="true"` required for user-requested `http://` downloads and LAN test servers | Retained with documented justification; sensitive auth headers are never persisted to disk and are stripped on cross-origin / scheme-downgrade redirects |

---

## 4. Verification Status

- **VERIFIED (Local):**
  - `packages/dm_core`: `dart analyze` clean, **152/152** tests passed (including `test/security_test.dart` with cross-origin 302 shedding, `https://`→`http://` scheme check, `file://` redirect rejection, `sanitizeFileName`, `deleteTorrentFolder` boundary, `CaptureServer` DNS rebinding/Origin/token/oversize, `buildMediaDownloadArgs`).
  - `app`: `flutter analyze` clean, **35/35** tests passed.
  - `extension`: `npm test` **11/11** passed.
  - Local vs CI `v1.2.1` debug cert mismatch confirmed via `keytool`.
  - macOS FileVault status confirmed: `FileVault is On.`
  - `v1.2.1` APK SHA-256, ZIP CRC, ELF 16KB alignment (0 misaligned ELF `.so` libs).
- **VERIFIED (CI — `android-apk.yml`, run `51417096903`, `upload_to_release=false`):**
  - Artifact: `NJDownloaderManager-android-arm64-release.apk` (`154M`, standalone, no split)
  - SHA-256: `c58dac840c1398b7b9933218cc03d003478e65d07fb0fb94a596174332399091`
  - `aapt dump badging`: `package='dev.dmapp.download_manager'`, `versionCode='2005'`, `versionName='1.2.2'`, `sdkVersion='24'`, `targetSdkVersion='36'`, `application-label='NJ Downloader Manager'`, `native-code='arm64-v8a' 'armeabi-v7a' 'x86_64'`
  - `apksigner verify`: Verifies (v2 scheme `true`, `CN=NJ Downloader Manager, O=Devbyfrkan, C=TR`, RSA 4096-bit, cert SHA-256 `dc6734aca2216a4e62bab9e7f8a93565bb4b57f13503d462029d3e414f716b57`)
  - `zipalign -c -P 16 -v 4`: PASSED
  - ELF 16KB alignment check: ALL 12 ELF `.so` libs (`arm64-v8a` & `x86_64`) aligned to `16384` or `65536`; **0 misaligned**.
  - Temp keystore deleted in `if: always()` cleanup step.
  - **Public release upload intentionally held** (`upload_to_release=false`, `--clobber` removed) until `v1.2.2` desktop CI completes and user confirms release promotion.
- **IN PROGRESS (CI — `v1.2.2` desktop/extension, run `51415024220`):**
  - Passed (5/7): `App (Windows)`, `App (Linux)`, `Core tests (windows-latest)`, `Core tests (ubuntu-latest)`, `Browser extension (Chrome/Brave/Edge)`.
  - Pending/Queue-cancelled: `App (macOS)` queued, `Core tests (macos-latest)` cancelled by GitHub macOS runner pool congestion (no code failure).
- **NOT VERIFIED / PENDING:**
  - **OSV / Gradle transitive CVE / SBOM automated scan:** Not yet executed on CI or locally.
  - **Android hosted install/launch smoke:** Not yet executed on a hosted emulator/runner.
  - **Physical Galaxy S25 install & runtime test:** Not performed; S25 install outcome remains **unconfirmed**.
  - **Standalone encrypted offline backup of `recovery.txt`:** Recommended user follow-up (currently protected by `0600` + FileVault full-disk encryption only).

## 5. Remaining Limitations

1. **No 100% security claim:** External runtimes (`yt-dlp`, embedded Python, `ffmpeg` via GPL-3.0 `youtubedl-android:0.18.1`) are third-party components and should be tracked for updates/CVEs independently.
2. **Android WebView private tab:** Android WebView shares a single cookie pool across controllers; this limitation is surfaced honestly in-app.
3. **Upload gate:** Do not upload the new Android APK to a public GitHub Release until `versionCode > 2004`, signature check, `zipalign 16KB`, `apksigner`, `aapt`, ELF 16KB, and audit gates all pass.
