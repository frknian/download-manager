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
- **Monotonic `versionCode` fix:** Because `v1.2.1` split APK used `versionCode=2004`, standalone `1.2.2+5` (`versionCode=5`) would cause a version downgrade (`INSTALL_FAILED_VERSION_DOWNGRADE`). Bumped `app/pubspec.yaml` monotonically (`1.2.2+2005` → `1.2.5+2008`, `versionCode=2008 > 2004`).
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
| SEC-04 | **MEDIUM** | Version Code Regression | Switching from `--split-per-abi` (`2004`) to standalone `+5` would trigger `INSTALL_FAILED_VERSION_DOWNGRADE` | Bumped `app/pubspec.yaml` monotonically to **`1.2.5+2008`** (`> 2004`) |
| SEC-05 | **LOW** | Subprocess Bridge (`MASVS-CODE`) | `YtDlpBridge.kt` did not defensively validate URL scheme before passing to `YoutubeDLRequest` | Added explicit `http://`/`https://` prefix check in `YtDlpBridge.kt` |
| SEC-06 | **LOW** | Local Server Error Leak (`MASVS-NETWORK`) | `CaptureServer` returned raw exception string `internal: $e` | Changed to generic `internal_error` JSON in `capture_server.dart` |
| SEC-07 | **LOW** | Torrent Finalize (`MASVS-STORAGE`) | Multi-file `_finalize` used raw `model.name` without `p.isWithin(folder, inner)` check | Sanitized `model.name` and enforced `p.isWithin(folder, inner)` in `torrent_worker.dart` |
| SEC-08 | **INFO** | Release Signing (`MASVS-CRYPTO`) | `build.gradle.kts` unconditionally used debug signing | Added opt-in release signing via env vars / `key.properties`; CI workflow enforces permanent NJ cert fingerprint and deletes temp keystore in `if: always()` |
| SEC-09 | **INFO** | Cleartext Traffic (`MASVS-NETWORK`) | `android:usesCleartextTraffic="true"` required for user-requested `http://` downloads and LAN test servers | Retained with documented justification; sensitive auth headers are never persisted to disk and are stripped on cross-origin / scheme-downgrade redirects |
| SEC-10 | **HIGH** | Transitive Android Maven CVEs (`MASVS-CODE`) | Pinned `OSV-Scanner v2.8.1` on `v1.2.4` (`51423750822`) flagged 29 transitive Maven vulnerabilities (`commons-compress@1.12`: 7, `commons-io@2.5`: 2, `jackson-core@2.11.1`: 4, `jackson-databind@2.11.1`: 15, `guava@33.3.1-android`: 1) | Added `jackson-bom:2.23.1` + Gradle `constraints` (`commons-compress:1.28.0`, `commons-io:2.22.0`, `jackson-core:2.23.1`, `jackson-databind:2.23.1`, `guava:33.8.0-android`); `v1.2.5` (`51426330562`) reports **0 OSV findings** |

---

## 4. Verification Status (`v1.2.5`, Release Published)

- **VERIFIED (Local — macOS `1.2.5+2008`, commit `3cdc5be`):**
  - `packages/dm_core`: `dart analyze` clean, **152/152** tests passed (last run on `4878fca`; unchanged Dart source in `3cdc5be`).
  - `app`: `flutter analyze` clean, **35/35** tests passed; `flutter build macos --release` succeeded (51.7 MB app).
  - `extension`: `npm test` **11/11** passed; `0` runtime npm dependencies.
  - `codesign --verify --deep --strict`: `valid on disk`, `satisfies its Designated Requirement`; `lipo -archs`: `x86_64 arm64`.
  - Localhost smoke: `GET http://127.0.0.1:38765/status` (unauthenticated) returned `HTTP 401`.
  - Installed to `/Applications/download_manager.app` (`1.2.5`, `2008`, `NJ Downloader Manager`, `dev.dmapp.downloadManager`); `~/Library/Application Support/dev.dmapp.downloadManager` preserved.
  - Packaged: `NJDownloaderManager-macos.zip` (`20,644,905` bytes, SHA-256 `daaccf906f0f3cc9723be5edb2d5e1a6e0c553a5f9c52090a52221d335c07751`).
  - Local vs CI `v1.2.1` debug cert mismatch confirmed via `keytool`; macOS FileVault status confirmed: `FileVault is On.`
- **VERIFIED (CI — `v1.2.5`, commit `3cdc5be`, run `51426330562`):**
  - `Security scan (OSV Dart+Maven + CycloneDX SBOM)` (job `158907502647`): **SUCCESS**
    - CycloneDX 1.5 SBOM generated (`nj-downloader-manager-sbom.cdx.json`, `33,466` bytes, SHA-256 `a40263c6094744b05221d0121ca0628eb6b52fb8aec5892d4d6a9a28e14b0a17`): **111 Dart Pub, 84 Gradle Maven, 196 total components** (1 vendored `dtorrent_task_v2` without PURL logged transparently).
    - Pinned `OSV-Scanner v2.8.1` (SHA-256 verified): scanned `dm_core/pubspec.lock` (58), `app/pubspec.lock` (86), and CycloneDX SBOM (195) → **`OSV_EXIT_CODE=0`, `OSV total findings (Dart Pub + Gradle Maven): 0`**.
    - Browser extension runtime dependencies: **`0`**.
  - `App (Windows)` (job `158907502760`), `App (Linux)` (job `158907502009`), `Browser extension (Chrome/Brave/Edge)` (job `158907502651`), `Core tests (ubuntu-latest, windows-latest)`: **ALL SUCCESS**.
  - `App (macOS)` / `Core tests (macos-latest)`: cancelled due to GitHub macOS runner pool congestion; compensated by local `3cdc5be` universal macOS build/codesign/smoke above.
- **VERIFIED (CI — `android-apk.yml`, run `51431441481`, job `158925168850`, commit `90aec75` — `git diff 3cdc5be -- app packages extension` empty):**
  - `flutter analyze` + `flutter test`: **`35/35` passed**.
  - Artifact: `NJDownloaderManager-android-arm64-release.apk` (`161,614,108` bytes, standalone, no split)
  - SHA-256: `3811907a2636093dc0e380b7649b283542c5702bfbc241d2696d9c9f56bf543d`
  - `zipalign -c -P 16 -v 4`: PASSED
  - `apksigner verify`: `Verified using v2 scheme: true`, cert SHA-256 `dc6734aca2216a4e62bab9e7f8a93565bb4b57f13503d462029d3e414f716b57`, public key SHA-256 `c5a1ed679990a8afeeaab1a850b48303965bf276084be9976c4aacc6d08e21f4`
  - `aapt dump badging`: `package='dev.dmapp.download_manager'`, `versionCode='2008'`, `versionName='1.2.5'`, `sdkVersion='24'`, `targetSdkVersion='36'`, `application-label='NJ Downloader Manager'`, `native-code='arm64-v8a' 'armeabi-v7a' 'x86_64'`
  - ELF 16KB alignment check: ALL 12 ELF `.so` libs (`arm64-v8a` & `x86_64`) aligned to `16384` or `65536`; **0 misaligned**.
  - Clean install & launch smoke (`.github/scripts/android-smoke.sh` on GitHub-hosted Android API 35 `x86_64` emulator using separate `x86_64` test build from the same commit): `adb install` → `Success`, `versionCode=2008`, `versionName=1.2.5`, `am start -W` → `Status: ok` (`LaunchState: COLD`, `TotalTime: 2185`), **`RUNNING_PID=2127`**, **`ANDROID_API35_SMOKE=PASS`**.
  - Note: earlier `v1.2.5` run `51426330562` job `158907502530` failed solely due to `reactivecircus/android-emulator-runner@v2` running each line in a separate `sh -c` subshell (dropping `PID`). Fixed in `90aec75` via single-file `.github/scripts/android-smoke.sh`.
- **PUBLISHED RELEASE (`v1.2.5`, preserved):** `https://github.com/frknian/download-manager/releases/tag/v1.2.5` (7 assets; older tags `v1.0.0`–`v1.2.5` preserved).

---

## 6. `v1.3.0` (`NEJDownloader`, `1.3.0+2009`, commit `bccce3f`) Verification Addendum

- **Date:** 2026-12-24
- **Changes audited:**
  - Rebranded user-facing identity to **NEJDownloader** with new crimson `#D92335` **NEJ** + downward white download arrow vector/adaptive icons (existing bundle/package IDs, data paths, GitHub slug `frknian/download-manager`, and permanent RSA 4096 signing key `dc6734ac...` preserved).
  - Removed Instagram Stories tab and unused story code (`story_page.dart`); legacy `settings.json` keys migrate without error.
  - Added pure white (`#FFFFFF`) / pure black (`#000000`) / System theme modes (`AppThemeMode`).
  - Added local zero-dependency `AdBlocker` (`packages/dm_core/lib/src/adblock.dart`) with first-party & Google Search protection, global toggle, and per-site exceptions.
  - Added `media_detect.dart` (`parseHlsManifest`, `parseDashManifest`, `inspectMediaCandidate` via `openUrlFollowingRedirects`, `dedupeAndSortMedia`) with safe rejection of DRM-protected manifests (`SAMPLE-AES`, Widevine, PlayReady, `ContentProtection`).
  - Zero new pub or npm dependencies added.
- **VERIFIED (Local):**
  - `packages/dm_core`: `dart analyze` clean, **163/163** tests passed.
  - `app`: `flutter analyze` clean, **37/37** tests passed.
  - `extension`: `npm test` **11/11** passed (`0` runtime dependencies).
  - Local macOS universal (`x86_64 arm64`) release (`49M`, zip `20,687,310` B, SHA-256 `972d2928b3657737e86eaca343c301651c003537bff37d9fe36e18fd933b601c`), `codesign --verify --deep --strict` OK, loopback `GET /status` → `HTTP 401`, idle RSS RAM `154,768 KB` (~151 MB). Installed at `/Applications/download_manager.app` (`1.3.0`, `2009`, `NEJDownloader`, `dev.dmapp.downloadManager`); old `1.2.5` app + regenerable build/temp folders (~1.77 GB total) moved reversibly to `~/.Trash/`.
- **VERIFIED (CI — `v1.3.0`, run `51440916764`, ALL 10/10 jobs green after rerun of flaky Windows file-handle test):**
  - `Security scan`: CycloneDX 1.5 SBOM (`111` Dart Pub, `84` Gradle Maven, `196` components), pinned `OSV-Scanner v2.8.1`: **`OSV_EXIT_CODE=0`, `0` findings**, extension runtime deps **`0`**.
  - `App (Android)`: `dev.dmapp.download_manager`, `versionCode='2009'`, `versionName='1.3.0'`, `application-label:'NEJDownloader'`, cert `dc6734aca2216a4e62bab9e7f8a93565bb4b57f13503d462029d3e414f716b57`, `zipalign -c -P 16 -v 4` OK, `ELF 16KB check: ALL OK (0 misaligned)`, SHA-256 **`0f67da38a10992284f671b355ee2588bbb39edabd6f8cff0dd31a920d5eb12bc`**, hosted API 35 `x86_64` emulator smoke **`RUNNING_PID=2071` / `ANDROID_API35_SMOKE=PASS`**.
  - `App (macOS)`, `App (Windows)`, `App (Linux)`, `Browser extension`, `Core tests (ubuntu/macos/windows)`, `Publish release`: **ALL SUCCESS**.
- **PUBLISHED RELEASE:** `https://github.com/frknian/download-manager/releases/tag/v1.3.0` (7/7 assets verified `HTTP 200` and exact byte sizes).
- **NOT VERIFIED / PENDING:**
  - **Physical Galaxy S25 install & runtime test:** Not performed; S25 install outcome remains **unconfirmed**.
  - **Embedded binary `.zip.so` interiors (`libpython.zip.so`, `libffmpeg.zip.so`):** Non-ELF zip archives extracted at runtime by GPL-3.0 `youtubedl-android:0.18.1`; **not** auto-indexed by OSV-Scanner.
  - **Standalone encrypted offline backup of `recovery.txt`:** Recommended user follow-up (currently protected by `0600` + FileVault full-disk encryption only).

## 5. Remaining Limitations

1. **No 100% security claim:** External runtimes (`yt-dlp`, embedded Python, `ffmpeg` via GPL-3.0 `youtubedl-android:0.18.1`) are third-party components and should be tracked for updates/CVEs independently.
2. **Android WebView private tab:** Android WebView shares a single cookie pool across controllers; this limitation is surfaced honestly in-app.
3. **Certificate switch caveat:** Switching from an earlier debug-signed install to the permanent NJ release certificate cannot upgrade in place across different signatures; do not clear user data without backup.
