## Downloads

| Platform | Asset |
|---|---|
| macOS (Apple Silicon / universal CI build) | `NJDownloaderManager-macos.zip` |
| Windows 10 / 11 (64-bit) | `NJDownloaderManager-windows.zip` |
| Linux (x64 bundle) | `NJDownloaderManager-linux.tar.gz` |
| Chrome / Brave / Edge MV3 Extension (optional) | `NJDownloaderManager-extension.zip` |

Installation steps are in the [README](https://github.com/frknian/indirme-yoneticisi#quick-install).

## What's New in v1.2.0

- **NJ Downloader Manager Brand & Red Logo:** New original crimson (`#D92335`) NJ monogram + downward download arrow across macOS, Windows, Linux, Android, and browser extension icons. Existing bundle IDs and stored user data remain unchanged.
- **Core Engine (`dm_core`):** Batch URL parser, download category classification (`Video`, `Audio`, `Documents`, `Archives`, `Software`, `Images`, `Torrents`, `Other`), duplicate URL warning, extensionless response header detection (`Content-Disposition` / `Content-Type`), POSIX free disk space helper, and authenticated `GET /status` endpoint on `127.0.0.1` (also supporting `edge-extension://` origin).
- **Mobile Browser (Android):** Multi-tab browsing, non-incognito tab restore, honest private-tab isolation warning (Android WebView shares cookie pool), extensionless download detection, and multi-media selection checkboxes.
- **Instagram Stories:** Honest public/unauthenticated check mode added alongside the optional logged-in browser mode. Note: Instagram currently requires authentication even for official public accounts' stories; unauthenticated access is **not** guaranteed.
- **Browser Extension (Chrome / Brave / Edge MV3):** Rebranded with live queue & progress summary via authenticated `GET /status`, minimal permissions (`downloads`, `contextMenus`, `storage`), and guaranteed offline fallback.
- **CI Matrix:** Added Linux desktop release build (`app-linux`) alongside macOS, Windows, and extension packaging.

## Notes

- Desktop binaries are unsigned; see the README for first-launch OS security instructions.
- Video and MP3 downloads on desktop require `yt-dlp` and `ffmpeg`.
- DRM-protected platforms (Netflix, Disney+, Prime Video, etc.) are explicitly rejected; DRM is never bypassed.
- Android APK is not published from CI because it requires a release signing key and includes GPL-3.0 `youtubedl-android`.
