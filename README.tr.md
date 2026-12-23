<p align="center">
  <img src="app/assets/logo/logo.svg" alt="NEJDownloader logosu" width="96" height="96">
</p>

# NEJDownloader (Türkçe Özet)

İngilizce tam dokümantasyon için [README.md](README.md) dosyasına bakın.

Parçalı, duraklatılabilir ve çökmeden kurtulabilen; torrent, video/ses, Google varsayılan yerleşik tarayıcı, yerel reklam engelleyici, tam beyaz/siyah tema ve Chrome/Brave/Edge MV3 eklentisi destekli indirme yöneticisi.

## İndirme

[Son sürüm sayfasından](https://github.com/frknian/download-manager/releases/latest) uygun paketi indirin:

- macOS (universal): `NEJDownloader-macos.zip`
- Windows 10/11 (64 bit): `NEJDownloader-windows.zip`
- Linux (x64): `NEJDownloader-linux.tar.gz`
- Android arm64 (**kalıcı imzalı, standalone**): `NEJDownloader-android-arm64-release.apk` (+ `.sha256`) — RSA 4096 kalıcı sertifikayla (`dc6734ac...`) imzalandı, hosted Android API 35 `x86_64` emülatörde temiz kurulum/açılış geçti; fiziksel Galaxy S25'te henüz test edilmedi. Eski debug-imzalı sürüm üzerine yerinde güncellenemez; yeniden kurulum öncesi veriyi yedekleyin.
- Chrome / Brave / Edge eklentisi (MV3): `NEJDownloader-extension.zip`
- CycloneDX 1.5 SBOM: `nejdownloader-sbom.cdx.json`

## Öne Çıkanlar (v1.3.0)

- **Yeni marka ve kırmızı logo:** `#D92335` kırmızı zeminli özgün **NEJ** monogramı ve beyaz indirme oku. Mevcut paket kimlikleri, repo slug'ı (`frknian/download-manager`) ve kullanıcı verileri korunur.
- **Saf Beyaz / Saf Siyah / Sistem Tema:** Ayarlar'dan **Sistem**, **Açık** (`#FFFFFF`) veya **Koyu** (`#000000`) görünüm seçimi.
- **Google Varsayılan Tarayıcı & Yerel AdBlocker:** Android'in yerel Chromium tabanlı WebView motoruyla (Google Chrome uygulamasından bağımsız) Google arama varsayılan başlangıç ekranı, çoklu sekme, gizli sekme uyarısı, yerel reklam/izleyici engelleyici ve site bazlı istisnalar.
- **Tüm Medya Algılama Alt Paneli:** Video, ses, anlamlı görsel (`>=200px`), doğrudan dosya ve dinamik `fetch`/`XHR` adayları; DRM'siz HLS (`.m3u8`) / DASH (`.mpd`) çözünürlük grupları (`1080p`/`720p`/`480p`), gerçek/tahmin/bilinmiyor boyut, ayrı ses+video uyarısı, DRM güvenli ret, öğe başına kırmızı **İndir**, **Önizle**, **Paylaş**, **Kaydet** ve toplu kuyruğa ekleme.
- **Story sekmesi kaldırıldı:** Eski `settings.json` anahtarları çökme olmadan göç ettirilir.
- **Güvenlik:** `v1.2.5` OSV-Scanner v2.8.1 kapısı, `android:allowBackup="false"`, daraltılmış `FileProvider` ve çapraz köken/`https://`→`http://` kimlik bilgisi temizleme korundu.

## Lisans

Proje kodu [MIT](LICENSE), `dtorrent_task_v2` BSD 3-Clause lisanslıdır. Android APK'sı **GPL-3.0** lisanslı `youtubedl-android` içerdiğinden GPL-3.0 koşullarına tabidir.
