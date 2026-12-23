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
- Verified locally: `dm_core` analyze & tests (145/145), `extension` tests (11/11), Instagram public story negative feasibility check, logo visual inspection (1024px & 48px).
- Pending verification in this run: `app` Flutter tests, macOS release build + smoke test, GitHub Actions CI matrix (macOS/Windows/Linux/extension), `v1.2.0` release assets.
- Not locally testable: Physical Android S25 / APK build (no Android SDK/NDK installed), Windows & Linux native GUI smoke (built in CI).

## Next Single Step
Finish `app` test suite, run macOS release build + smoke test, commit/push `main` and `v1.2.0`, and verify the GitHub Actions release assets.
