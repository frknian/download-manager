# HANDOFF — NJ Downloader Manager

**Date:** 2026-12-23
**Current version:** `1.2.5+2008` (release tag: `v1.2.5`, app source commit: `3cdc5be`; older tags `v1.0.0`–`v1.2.4` preserved)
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

## v1.2.5 Release & Security Gate Complete (2026-12-23)
- See `SECURITY_AUDIT.md` for full threat model, findings (SEC-01–SEC-10), fixes, and limitations.
- **GitHub Release:** `https://github.com/frknian/download-manager/releases/tag/v1.2.5` (7 assets, no `--clobber`):
  - `NJDownloaderManager-macos.zip` (`20,644,905` B, SHA-256 `daaccf906f0f3cc9723be5edb2d5e1a6e0c553a5f9c52090a52221d335c07751`) — built/codesigned/smoke-tested locally from `3cdc5be` (universal `x86_64 arm64`, `HTTP 401` on `127.0.0.1:38765/status`) and installed to `/Applications/download_manager.app` (`1.2.5`, `2008`, user data in `~/Library/Application Support/dev.dmapp.downloadManager` preserved).
  - `NJDownloaderManager-windows.zip` (`13,474,493` B, SHA-256 `c3d4283ad689bc498e92759235492d0fb512c1beb5dc3111d370252a08fc43d7`) — CI run `51426330562`.
  - `NJDownloaderManager-linux.tar.gz` (`10,789,437` B, SHA-256 `a79b2386f306208ab832506f6e82355a6b9a92d0568994e70fc389315935a3a3`) — CI run `51426330562`.
  - `NJDownloaderManager-extension.zip` (`28,701` B, SHA-256 `c909ad528da3cf13045bb14faa829fa9dda36b013c4b3c59fa5cbd01331f754f`) — CI run `51426330562` (`0` runtime deps).
  - `nj-downloader-manager-sbom.cdx.json` (`33,466` B, SHA-256 `a40263c6094744b05221d0121ca0628eb6b52fb8aec5892d4d6a9a28e14b0a17`) — CI run `51426330562` (CycloneDX 1.5, 196 components; pinned `OSV-Scanner v2.8.1` = **0 findings** across Dart Pub + Gradle Maven after patching 29 transitive Maven CVEs).
  - `NJDownloaderManager-android-arm64-release.apk` (`161,614,108` B, SHA-256 `3811907a2636093dc0e380b7649b283542c5702bfbc241d2696d9c9f56bf543d`) & `.sha256` (`112` B) — CI `android-apk.yml` run `51431441481` (`90aec75`, identical `app/`/`packages/`/`extension/` source to `3cdc5be`). Permanent NJ RSA 4096 cert (`dc6734aca2216a4e62bab9e7f8a93565bb4b57f13503d462029d3e414f716b57`), `versionCode=2008`, `versionName=1.2.5`, `zipalign -c -P 16 -v 4` OK, ELF 16KB 0 misaligned, hosted API 35 x86_64 emulator smoke **`RUNNING_PID=2127` / `ANDROID_API35_SMOKE=PASS`**.
- **CI harness fix (`90aec75`):** Extracted `reactivecircus/android-emulator-runner@v2` smoke steps into `.github/scripts/android-smoke.sh` because the action runs each script line in a separate `sh -c` process (causing `PID` to be dropped in `51426330562`).
- **Not verified:** Physical Galaxy S25 install & runtime test, Windows/Linux live GUI interaction, binary `.zip.so` interiors (`libpython.zip.so`, `libffmpeg.zip.so`) not auto-indexed by OSV-Scanner.
- **User follow-up reminders:**
  - Move plaintext `~/.config/nj-downloader-signing/recovery.txt` (`0600`, FileVault On) into a password manager or encrypted offline backup.
  - Switching from an earlier debug-signed APK to the permanent NJ release key cannot upgrade in place; back up any needed downloads/history before reinstalling.

## Next Single Step
Optionally update the `devbyfrkan-world` catalog entry to `v1.2.5` (not touched in this session) and perform a real Galaxy S25 install/runtime check using the public `v1.2.5` APK URL.
