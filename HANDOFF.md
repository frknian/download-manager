# HANDOFF — NJ Downloader Manager

**Date:** 2026-12-23
**Current version:** `1.2.1+4` (tag target: `v1.2.1`; `v1.2.0` preserved)
**Repository:** `https://github.com/frknian/download-manager`

## Latest Decisions
- Rebranded user-facing identity to **NJ Downloader Manager** with original crimson `#D92335` NJ monogram + downward download arrow (`app/lib/src/ui/logo.dart`, `app/assets/logo/logo.svg`).
- Preserved all existing bundle IDs (`dev.dmapp.downloadManager`), executable name (`download_manager`), and local data paths (`settings.json`, `queue.json`, `browser.json`, `published.json`).
- Verified Instagram public story feasibility directly (`yt-dlp --no-config --flat-playlist -J https://www.instagram.com/stories/instagram/`): **login is required even for official public accounts**. Public mode (`probePublicStories`) is kept honest and non-bypassing; existing optional logged-in mode stays separate.
- Kept browser extension MV3 permissions strictly minimal (`downloads`, `contextMenus`, `storage`, `http://127.0.0.1/*`). Added authenticated `GET /status` endpoint on `CaptureServer` (supporting `chrome-extension://` and `edge-extension://` origins).
- Pinned GitHub Actions to **Flutter 3.47.9** (matching local `Flutter 3.47.9 • Dart 3.13.7`) because unpinned `stable` pulled Flutter `3.50.4`, which emits 16 `deprecated_member_use` INFO messages on `package:flutter/material.dart` (`material_ui` migration deferred until local toolchain upgrades to 3.50+). No analyzer rules hidden, no tests skipped.
- Android SDK/NDK is not installed locally; no large SDK downloads were performed. Physical Galaxy S25 testing remains pending until an Android build environment is available.

## Changed / Added Files
- Branding & Icons: `app/lib/src/ui/logo.dart`, `app/assets/logo/logo.svg`, `app/tool/install_icons.py`, generated Android/macOS/Windows/Linux/extension icons.
- Core engine (`packages/dm_core`):
  - `lib/src/batch.dart` (new: `parseBatchUrls`, `DownloadCategory`, `classifyDownloadCategory`, `availableDiskBytes`)
  - `lib/src/capture_server.dart` (`GET /status`, `edge-extension://` origin)
  - `lib/src/file_name.dart` (`isDownloadableResponse`)
  - `lib/src/probe.dart` (`contentDisposition`, `isDownloadable`)
  - `lib/src/queue.dart` (`findByUrl`)
  - `lib/dm_core.dart` (exports)
  - `test/features_test.dart` (new unit + integration tests)
- App (`app`):
  - `lib/main.dart`, `lib/src/app_controller.dart`, `lib/src/ui/home_page.dart`, `lib/src/ui/add_download_dialog.dart`, `lib/src/ui/story_page.dart`
  - `lib/src/browser/browser_store.dart`, `lib/src/browser/browser_page.dart`
  - `android/app/src/main/AndroidManifest.xml`, `macos/Runner/Info.plist`, `windows/runner/Runner.rc`, `windows/runner/main.cpp`, `linux/runner/my_application.cc`, `pubspec.yaml`
  - `test/nj_features_test.dart` (new)
- Extension (`extension`):
  - `manifest.json`, `lib.js`, `background.js`, `popup.html`, `popup.js`, `options.html`, `style.css`, `test/lib.test.mjs`
- CI & Docs:
  - `.github/workflows/ci.yml` (added `app-linux` matrix build, `NJDownloaderManager-*` artifact names)
  - `.github/release-notes.md`, `README.md` (English), `README.tr.md` (Turkish summary), `HANDOFF.md`, `DECISIONS.md`

## Verified vs Unverified
- Verified on GitHub Actions `v1.2.1` (run `51405110560`, all 8/8 green with pinned `Flutter 3.47.9`):
  - `Core tests (macos-latest, windows-latest, ubuntu-latest)`
  - `App (macOS)` (analyze + test + build + codesign + smoke)
  - `App (Windows)` (analyze + test + build + VC++ bundle + DLL check + smoke)
  - `App (Linux)` (analyze + build + package)
  - `Browser extension (Chrome/Brave/Edge)` (`npm test` + package)
  - `Publish release` → `https://github.com/frknian/download-manager/releases/tag/v1.2.1`
- Verified Android arm64 APK (manual workflow `android-apk.yml`, run `51411140534`, GitHub-hosted `ubuntu-latest`, **no local SDK/NDK installed**):
  - `NJDownloaderManager-android-arm64-debug-signed.apk` (`64,310,110` bytes, `HTTP 200` public download verified)
  - `SHA-256`: `757b702f71387e6ad5420f053aa1e2d4ada9a4d56b64dd11f10d9931c75af703`
  - `apksigner verify`: Verifies (v2 scheme `true`, signer `CN=Android Debug` — **test/sideload only**)
  - `aapt dump badging`: `package='dev.dmapp.download_manager'`, `versionCode='2004'`, `versionName='1.2.1'`, `minSdk='24'`, `targetSdk='36'`, `native-code='arm64-v8a'`, label `'NJ Downloader Manager'`
  - License: GPL-3.0 (`youtubedl-android:0.18.1` bundled; source code is public)
- Not tested in this run: Physical Android Galaxy S25 runtime testing, Windows/Linux live GUI interaction.
- Note on future permanent signing: No Android release keystore secret exists in GitHub repo secrets. Adding a permanent release keystore requires user approval & secrets setup (`KEYSTORE_BASE64`, passwords, alias); note that switching from debug key to release key causes signature mismatch on existing installs.

## Security Audit & v1.2.2 Status (2026-12-23)
- See `SECURITY_AUDIT.md` for full threat model, findings, fixes, and limitations.
- Verified local vs CI `v1.2.1` debug cert mismatch (`39:40:67:...` vs `48:10:EA:...`) explaining S25 `"Uygulama yüklenmedi"` (hypothesis pending device `adb logcat`).
- Permanent NJ release keystore created (user-approved) outside repo (`~/.config/nj-downloader-signing/`, `0700`/`0600`, FileVault On; note: move `recovery.txt` to password manager/encrypted backup). Public cert SHA-256: `dc6734aca2216a4e62bab9e7f8a93565bb4b57f13503d462029d3e414f716b57`.
- Verified `1.2.2+2005` permanently signed standalone APK artifact (CI run `51417096903`, `upload_to_release=false`):
  - SHA-256: `c58dac840c1398b7b9933218cc03d003478e65d07fb0fb94a596174332399091` (`154M`, `versionCode=2005`, `versionName=1.2.2`, `minSdk=24`, `targetSdk=36`)
  - Passed `zipalign -c -P 16 -v 4`, `apksigner verify` (v2, permanent NJ cert), `aapt dump badging`, and ELF 16KB check (0 misaligned).
- `v1.2.2` desktop CI (`51415024220`): 5/7 green; `macos-latest` runner pool queued/cancelled. Public `v1.2.2` release not yet created; APK upload held pending gate confirmation.
- **Not verified:** Physical Galaxy S25 install/runtime, hosted Android emulator smoke, OSV/Gradle CVE/SBOM scan.

## Next Single Step
Once GitHub `macos-latest` queue clears, rerun cancelled macOS jobs on `51415024220`, verify `v1.2.2` release creation, optionally run OSV/SBOM + hosted Android install smoke, and upload the verified `c58dac84...` APK (without `--clobber`).
