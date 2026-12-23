<p align="center">
  <img src="app/assets/logo/logo.svg" alt="NJ Downloader Manager logo" width="112" height="112">
</p>

<h1 align="center">NJ Downloader Manager</h1>

<p align="center">
  A segmented, resumable, crash-safe download manager for desktop and Android with torrent, media, built-in browser, and Chrome/Brave/Edge MV3 extension support.
</p>

> Türkçe özet için [README.tr.md](README.tr.md) dosyasına bakın.

## Quick Install

Download the latest release from [GitHub Releases](https://github.com/frknian/download-manager/releases/latest).

| Platform | File |
|---|---|
| macOS | `NJDownloaderManager-macos.zip` |
| Windows 10 / 11 (64-bit) | `NJDownloaderManager-windows.zip` |
| Linux (x64) | `NJDownloaderManager-linux.tar.gz` |
| Android arm64 (**test/sideload, debug-signed**) | `NJDownloaderManager-android-arm64-debug-signed.apk` (+ `.sha256`) |
| Chrome / Brave / Edge Extension (MV3) | `NJDownloaderManager-extension.zip` |

Desktop builds are unsigned, and the Android APK is currently **debug-signed** for testing/sideloading (built on GitHub Actions with `Flutter 3.47.9`, verified via `apksigner` and `aapt`, **not** yet tested on a physical Android device; future updates signed with a permanent release key will require reinstalling):
- **macOS:** Move `download_manager.app` to `/Applications`, open it, and if Gatekeeper prompts, approve under **System Settings > Privacy & Security > Open Anyway**.
- **Windows:** Extract the full ZIP folder first (do not run from inside the ZIP), run `download_manager.exe`, and click **More info > Run anyway** if SmartScreen prompts.
- **Linux:** Extract `NJDownloaderManager-linux.tar.gz` and run `./NJDownloaderManager/download_manager`.

## Features

- **Segmented parallel downloads (`dm_core`):** Up to 16 Range segments per file with automatic fallback to single-stream, pause/resume, atomic `.dmmeta` persistence, crash recovery, ETag/Last-Modified validation, exponential backoff with `Retry-After`, speed/ETA meter, per-download rate limit, and optional HTTP proxy.
- **Batch URLs & organization:** Paste multiple URLs (one per line) with automatic comment skipping, deduplication, duplicate-in-queue warnings, and category filter chips (`Video`, `Audio`, `Documents`, `Archives`, `Software`, `Images`, `Torrents`, `Other`).
- **Integrity & safety:** Optional SHA-256 verification, POSIX free disk space helper, and strict header sanitization (sensitive headers like `Authorization` and `Cookie` are never persisted).
- **Torrents:** Magnet and `.torrent` support via patched pure-Dart `dtorrent_task_v2` (BSD-3-Clause), isolated worker, path traversal protection, no auto-seeding after completion.
- **Media (Video / MP3):** Uses `yt-dlp` + `ffmpeg` on desktop (install via `brew install yt-dlp ffmpeg` or `winget install --id yt-dlp.yt-dlp -e`). DRM-protected platforms are rejected; DRM is never bypassed.
- **Browser Extension (Chrome / Brave / Edge MV3):** Connects strictly to `127.0.0.1` with `Host`, `Origin` (`chrome-extension://` and `edge-extension://`), and constant-time `X-DM-Token` pairing. Minimal permissions (`downloads`, `contextMenus`, `storage`; never requests `cookies`). Shows live queue counts and progress via `GET /status`. If the desktop app is closed, browser downloads continue untouched.
- **Android Built-in Browser:** Multi-tab browsing, restore of non-private tabs, honest private-tab warning (Android WebView shares a single cookie pool across controllers), extensionless download detection via `Content-Type` / `Content-Disposition`, multi-media selection checkboxes, long-press context menu, history, bookmarks, and desktop user-agent mode.
- **Instagram Stories (Android):** Defaults to an honest **public/unauthenticated check** mode alongside the optional logged-in browser session mode. Verified on Dec 23, 2026: Instagram currently requires login even for official public accounts' stories (`ERROR: [instagram:story] You need to log in to access this content`), so login-free access is **not** guaranteed.

## Repository Structure

| Path | Description |
|---|---|
| `packages/dm_core` | Pure Dart core engine: probing, segmentation, queue, batch parsing, categories, torrent, media, loopback capture server, CLI |
| `packages/third_party/dtorrent_task_v2` | Patched torrent engine (BSD 3-Clause, see `PATCHES.md`) |
| `app` | Flutter application (macOS, Windows, Linux, Android) |
| `extension` | Chromium Manifest V3 connector (Chrome, Brave, Edge) |

## Testing

```bash
cd packages/dm_core && dart analyze && dart test
cd app && flutter analyze && flutter test
cd extension && npm test
```

## Security & Privacy

- Capture server listens strictly on `127.0.0.1`, checks `Host`, `Origin`, and constant-time `X-DM-Token`.
- Extension never requests `cookies` permission.
- No telemetry, no shared accounts, no third-party cookies, no DRM/CAPTCHA bypass.
- Stored app identifiers (`dev.dmapp.downloadManager`) and local data paths are preserved from earlier versions.

## License

- Repository code: [MIT](LICENSE).
- `packages/third_party/dtorrent_task_v2`: BSD 3-Clause.
- Android builds bundle [youtubedl-android](https://github.com/yausername/youtubedl-android) (**GPL-3.0**), so distributed Android APKs are subject to GPL-3.0 terms.
