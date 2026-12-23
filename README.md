<p align="center">
  <img src="app/assets/logo/logo.svg" alt="NEJDownloader logo" width="112" height="112">
</p>

<h1 align="center">NEJDownloader</h1>

<p align="center">
  A segmented, resumable, crash-safe download manager for desktop and Android with torrent, media, Google-default built-in browser, local AdBlocker, pure white/black themes, and Chrome/Brave/Edge MV3 extension support.
</p>

> Türkçe özet için [README.tr.md](README.tr.md) dosyasına bakın.

## Quick Install

Download the latest release from [GitHub Releases](https://github.com/frknian/download-manager/releases/latest).

| Platform | File |
|---|---|
| macOS (universal) | `NEJDownloader-macos.zip` |
| Windows 10 / 11 (64-bit) | `NEJDownloader-windows.zip` |
| Linux (x64) | `NEJDownloader-linux.tar.gz` |
| Android arm64 (**standalone, permanently signed**) | `NEJDownloader-android-arm64-release.apk` (+ `.sha256`) |
| Chrome / Brave / Edge Extension (MV3) | `NEJDownloader-extension.zip` |
| CycloneDX 1.5 SBOM | `nejdownloader-sbom.cdx.json` |

Desktop builds are unsigned:
- **macOS:** Move `download_manager.app` (displayed as **NEJDownloader**) to `/Applications`, open it, and if Gatekeeper prompts, approve under **System Settings > Privacy & Security > Open Anyway**.
- **Windows:** Extract the full ZIP folder first (do not run from inside the ZIP), run `download_manager.exe`, and click **More info > Run anyway** if SmartScreen prompts.
- **Linux:** Extract `NEJDownloader-linux.tar.gz` and run `./NEJDownloader/download_manager`.
- **Android:** Permanently signed with the dedicated NEJDownloader RSA 4096 release key (public SHA-256: `dc6734aca2216a4e62bab9e7f8a93565bb4b57f13503d462029d3e414f716b57`). Switching from an older debug-signed build cannot upgrade in place; back up any needed data before reinstalling. Verified on a hosted Android API 35 `x86_64` emulator (not yet tested on a physical Galaxy S25).

## Features

- **Segmented parallel downloads (`dm_core`):** Up to 16 Range segments per file with automatic single-stream fallback, pause/resume, atomic `.dmmeta` persistence, crash recovery, ETag/Last-Modified validation, exponential backoff with `Retry-After`, speed/ETA meter, per-download rate limit, and optional HTTP proxy.
- **Pure White / Pure Black / System Themes:** Switch between **System**, **Light** (`#FFFFFF`), and **Dark** (`#000000`) with high-contrast red brand accents (`#D92335`).
- **Google-Default Built-in Browser (Android WebView):** Uses Android's native Chromium-based WebView (separate from the Google Chrome app) with Google search default, smart URL bar, multi-tab browsing, non-private tab restore, honest private-tab warning, history, bookmarks, desktop user-agent mode, and extensionless download detection (`Content-Type` / `Content-Disposition`).
- **Local AdBlocker:** Zero-dependency local host/path filter blocking known third-party ad & tracker domains, global toggle, per-site exceptions, blocked counter, and protection for Google search and first-party media playback.
- **All-Media Detection Sheet:** Detects `<video>`, `<audio>`, meaningful `<img>` (`>=200px`), direct files, and dynamic `fetch`/`XHR` candidates; parses non-DRM HLS (`.m3u8`) and DASH (`.mpd`) manifests by resolution (`1080p`/`720p`/`480p`), labels exact/estimated/unknown sizes, flags separate audio+video streams, safely rejects DRM-encrypted streams, and supports per-item red Download buttons, preview/player, share, bookmark, pause/queue, and batch queuing.
- **Batch URLs, integrity & torrents:** Multi-URL paste, duplicate warnings, category chips, optional SHA-256 verification, and magnet/`.torrent` support via patched pure-Dart `dtorrent_task_v2` (BSD-3-Clause).
- **Browser Extension (Chrome / Brave / Edge MV3):** Connects strictly to `127.0.0.1` with `Host`, `Origin`, and constant-time `X-DM-Token` pairing, minimal permissions (`downloads`, `contextMenus`, `storage`; no `cookies`), live `/status` queue summary, and safe offline fallback.

## Testing

```bash
cd packages/dm_core && dart analyze && dart test
cd app && flutter analyze && flutter test
cd extension && npm test
```

## Security & Privacy

- Capture server listens strictly on `127.0.0.1`, checks `Host`, `Origin`, and constant-time `X-DM-Token`.
- Cross-origin and `https://` → `http://` redirects strip `Authorization`, `Cookie`, and `Proxy-Authorization` headers.
- `android:allowBackup="false"`, scoped `FileProvider` (`downloads/`), and no DRM/CAPTCHA bypass.
- Full audit report: [SECURITY_AUDIT.md](SECURITY_AUDIT.md).
- Existing app IDs (`dev.dmapp.downloadManager`, `dev.dmapp.download_manager`), repository slug (`frknian/download-manager`), and local data paths are preserved.

## License

- Repository code: [MIT](LICENSE).
- `packages/third_party/dtorrent_task_v2`: BSD 3-Clause.
- Android builds bundle [youtubedl-android](https://github.com/yausername/youtubedl-android) (**GPL-3.0**), so distributed Android APKs are subject to GPL-3.0 terms.
