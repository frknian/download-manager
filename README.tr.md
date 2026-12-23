<p align="center">
  <img src="app/assets/logo/logo.svg" alt="NJ Downloader Manager logosu" width="96" height="96">
</p>

# NJ Downloader Manager (Türkçe Özet)

İngilizce tam dokümantasyon için [README.md](README.md) dosyasına bakın.

Parçalı, duraklatılabilir ve çökmeden kurtulabilen; torrent, video/ses, Android yerleşik tarayıcı ve Chrome/Brave/Edge MV3 eklentisi destekli indirme yöneticisi.

## İndirme

[Son sürüm sayfasından](https://github.com/frknian/download-manager/releases/latest) uygun paketi indirin:

- macOS: `NJDownloaderManager-macos.zip`
- Windows 10/11 (64 bit): `NJDownloaderManager-windows.zip`
- Linux (x64): `NJDownloaderManager-linux.tar.gz`
- Android arm64 (**test/sideload, debug-imzalı**): `NJDownloaderManager-android-arm64-debug-signed.apk` (+ `.sha256`) — GitHub Actions üzerinde `Flutter 3.47.9` ile derlenip `apksigner` ve `aapt` ile doğrulandı; fiziksel cihazda henüz test edilmedi. İleride kalıcı imza anahtarıyla yayınlanırsa güncelleme yerine yeniden kurulum gerekir.
- Chrome / Brave / Edge eklentisi (MV3): `NJDownloaderManager-extension.zip`

## Öne Çıkanlar

- **Yeni marka ve kırmızı logo:** `#D92335` kırmızı zeminli özgün **NJ** monogramı ve aşağı yönlü indirme oku. Mevcut paket kimlikleri ve kayıtlı kullanıcı verileri korunur.
- **İndirme motoru:** 16 parçaya kadar paralel Range indirme, SHA-256 doğrulama, toplu URL yapıştırma, kategori filtreleme, yinelenen bağlantı uyarısı, uzantısız dosya (`Content-Type`/`Content-Disposition`) algılama, hız/ETA ve güvenli geri deneme.
- **Tarayıcı eklentisi:** `127.0.0.1` + `Host`/`Origin`/`X-DM-Token` güvenliği, minimum izinler (`downloads`, `contextMenus`, `storage`), canlı kuyruk ve ilerleme (`/status`), uygulama kapalıyken tarayıcı indirmesini koruma.
- **Mobil tarayıcı (Android):** Çoklu sekme, normal sekmeleri geri yükleme, dürüst gizli sekme uyarısı (WebView ortak çerez havuzu), uzantısız indirme algılama ve çoklu medya seçimi.
- **Instagram hikayeleri:** Varsayılan **oturumsuz dene** kipi eklendi; mevcut **oturumlu** kip isteğe bağlı olarak korunur. 23 Aralık 2026 canlı kontrolünde Instagram herkese açık `@instagram` hesabında dahi giriş zorunlu tutmuştur; oturumsuz erişim garanti edilmez.

## Lisans

Proje kodu [MIT](LICENSE), `dtorrent_task_v2` BSD 3-Clause lisanslıdır. Android APK'sı **GPL-3.0** lisanslı `youtubedl-android` içerdiğinden GPL-3.0 koşullarına tabidir.
