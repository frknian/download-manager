# HANDOFF — NEJDownloader

**Date:** 2026-12-24
**Current version:** `1.3.0+2009` (release tag: `v1.3.0`, source commit: `bccce3f`; older tags `v1.0.0`–`v1.2.5` preserved)
**Repository:** `https://github.com/frknian/download-manager` (slug preserved)

## Latest Release: NEJDownloader `v1.3.0`
- **GitHub Release:** `https://github.com/frknian/download-manager/releases/tag/v1.3.0` (10/10 CI jobs green on run `51440916764`, 7/7 assets verified `HTTP 200`):
  - `NEJDownloader-macos.zip` (`20,719,953` B, CI build; local `bccce3f` universal build `49M`, zip `20,687,310` B, SHA-256 `972d2928b3657737e86eaca343c301651c003537bff37d9fe36e18fd933b601c`)
  - `NEJDownloader-windows.zip` (`13,491,941` B)
  - `NEJDownloader-linux.tar.gz` (`10,799,767` B)
  - `NEJDownloader-extension.zip` (`29,799` B, `0` runtime deps)
  - `NEJDownloader-android-arm64-release.apk` (`161,654,756` B, SHA-256 `0f67da38a10992284f671b355ee2588bbb39edabd6f8cff0dd31a920d5eb12bc`) & `.sha256` (`106` B)
  - `nejdownloader-sbom.cdx.json` (`33,458` B, CycloneDX 1.5, 196 components; pinned `OSV-Scanner v2.8.1` = **`0` findings**)
- **What changed in `v1.3.0`:**
  - Rebranded to **NEJDownloader** with new crimson `#D92335` **NEJ** monogram + white downward download arrow logo across Android, macOS, Windows, Linux, and MV3 extension. Preserved app/bundle IDs (`dev.dmapp.downloadManager`, `dev.dmapp.download_manager`), local data paths, and permanent RSA 4096 signing key (`dc6734aca2216a4e62bab9e7f8a93565bb4b57f13503d462029d3e414f716b57`).
  - Removed Instagram Stories tab and unused `story_page.dart` / story helpers; legacy `settings.json` keys migrate safely.
  - Added pure white (`#FFFFFF`), pure black (`#000000`), and System theme modes (`AppThemeMode`) with red accents.
  - Built-in Android browser defaults to **Google** search/start page (native Chromium-based WebView, honestly separate from Google Chrome app).
  - Added zero-dependency local **AdBlocker** (`packages/dm_core/lib/src/adblock.dart`) with global toggle, per-site exceptions, blocked counter, and first-party/Google search protection.
  - Added **all-media detection bottom sheet** (`media_detect.dart`, `page_script.dart`, `browser_page.dart`): video, audio, meaningful images (`>=200px`), dynamic `fetch`/`XHR` candidates, non-DRM HLS/DASH resolution grouping (`1080p`/`720p`/`480p`), exact/estimated/unknown sizes, separate audio+video badge, safe DRM rejection, per-item red Download, preview (`PlayerPage.preview`), share, bookmark, pause/queue, and multi-select batch queuing.
- **Verification:**
  - Local tests: `dm_core` **`163/163`**, `app` **`37/37`**, `extension` **`11/11`** (zero analyze issues, zero new deps).
  - Android CI (`158967595960`): `zipalign -c -P 16 -v 4` OK, `apksigner` v2 permanent NJ cert OK, `ELF 16KB` (`0 misaligned`), `versionCode=2009`, `versionName=1.3.0`, `application-label='NEJDownloader'`, hosted API 35 `x86_64` smoke **`RUNNING_PID=2071` / `ANDROID_API35_SMOKE=PASS`**.
  - Local macOS install: `/Applications/download_manager.app` (`1.3.0`, `2009`, `NEJDownloader`, `dev.dmapp.downloadManager`, universal `x86_64 arm64`, `codesign` OK, loopback `GET /status` → `HTTP 401`, idle RSS RAM **`~151 MB`**). User data in `~/Library/Application Support/dev.dmapp.downloadManager` preserved.
  - Storage cleanup (reversible `~/.Trash/`, NOT emptied): old `1.2.5` app (`49M`), `app/build` (`1.5G`), `/tmp/nj_v125_release` (`197M`), `/tmp/nj_v130_release` (`21M`) — **~1.77 GB** moved to Trash. Signing key (`~/.config/nj-downloader-signing/`) untouched.
- **Not verified:**
  - Physical Galaxy S25 install & runtime test (note: certificate switch from older debug-signed APK cannot upgrade in place; back up needed data first).
  - Embedded binary `.zip.so` interiors (`libpython.zip.so`, `libffmpeg.zip.so`) are not auto-indexed by OSV-Scanner.
  - Plaintext `~/.config/nj-downloader-signing/recovery.txt` (`0600`, FileVault On) should be moved to a password manager / encrypted offline backup.

## Next Single Step
Optionally perform a physical Galaxy S25 install/runtime test with the `v1.3.0` public APK URL and move `recovery.txt` into a password manager.
