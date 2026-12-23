import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dm_core/dm_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'format.dart';
import 'platform_bridge.dart';
import 'settings.dart';

/// UI ile çekirdek arasındaki tek bağlantı noktası.
class AppController extends ChangeNotifier {
  AppController({
    required this.settings,
    required this.queue,
    required this.bridge,
    required this.settingsFile,
    Map<String, String> published = const {},
  }) : _published = {...published} {
    _subscriptions
      ..add(queue.changes.listen((_) => _onQueueChanged()))
      ..add(bridge.sharedUrls.listen(_onSharedUrl))
      ..add(bridge.pauseAllRequests.listen((_) => unawaited(pauseAll())));
  }

  static Future<AppController> create() async {
    final support = await getApplicationSupportDirectory();
    final defaultDir = await _defaultDownloadDirectory(support);
    final settingsFile = File(p.join(support.path, 'settings.json'));
    final settings = await AppSettings.load(
      settingsFile,
      defaultDirectory: defaultDir,
    );
    // Android'de seçili klasör yoktur: dosyalar önce uygulama klasörüne iner.
    if (Platform.isAndroid) settings.downloadDirectory = defaultDir;
    await settings.save(settingsFile);

    final queue = DownloadQueue(
      maxConcurrent: settings.maxConcurrent,
      tuning: settings.tuning,
      persistPath: p.join(support.path, 'queue.json'),
    );
    final controller = AppController(
      settings: settings,
      queue: queue,
      bridge: PlatformBridge(),
      settingsFile: settingsFile,
      published: await _loadPublished(
        File(p.join(support.path, 'published.json')),
      ),
    );
    await controller._initialize();
    return controller;
  }

  static Future<String> _defaultDownloadDirectory(Directory support) async {
    if (Platform.isAndroid) {
      final external = await getExternalStorageDirectory();
      return p.join((external ?? support).path, 'downloads');
    }
    final downloads = await getDownloadsDirectory();
    return downloads?.path ?? p.join(support.path, 'downloads');
  }

  final AppSettings settings;
  final DownloadQueue queue;
  final PlatformBridge bridge;
  final File settingsFile;

  /// Android: görev kimliği → İndirilenler'deki kopyanın content:// adresi.
  final Map<String, String> _published;

  final List<StreamSubscription<Object?>> _subscriptions = [];
  final Set<String> _publishAttempted = {};
  final StreamController<String> _incomingUrls = StreamController.broadcast();
  CaptureServer? _captureServer;
  DownloadException? _captureError;
  DownloadException? _startupError;
  String? _pendingUrl;
  String? _publishError;
  Future<void> _settingsWrite = Future.value();
  DateTime _lastForegroundUpdate = DateTime.fromMillisecondsSinceEpoch(0);
  bool _foregroundRunning = false;
  bool _notificationAsked = false;
  bool _foregroundBlocked = false;

  static bool get isDesktop =>
      Platform.isMacOS || Platform.isWindows || Platform.isLinux;

  List<DownloadTask> get tasks => queue.tasks;

  /// Yakalama sunucusu başlatılamadıysa nedeni.
  DownloadException? get captureError => _captureError;
  bool get captureRunning => _captureServer?.isRunning ?? false;

  /// Kayıtlı liste açılışta okunamadıysa nedeni.
  DownloadException? get startupError => _startupError;

  /// Sistem foreground service'e izin vermedi; indirmeler arka planda durabilir.
  bool get foregroundBlocked => _foregroundBlocked;

  /// Son MediaStore aktarım hatası; dosya uygulama klasöründe kalır.
  String? get publishError => _publishError;

  void clearPublishError() {
    _publishError = null;
    notifyListeners();
  }

  final StreamController<Uri> _browserRequests = StreamController.broadcast();

  /// Uygulama içi tarayıcıda açılması istenen adresler (ör. Instagram girişi).
  Stream<Uri> get browserRequests => _browserRequests.stream;

  void openInBrowser(Uri url) => _browserRequests.add(url);

  /// Paylaşımla gelen adres; UI onay penceresi açmak için dinler.
  Stream<String> get incomingUrls => _incomingUrls.stream;

  /// Abone olmadan önce gelen paylaşımı bir kez verir.
  String? takePendingUrl() {
    final url = _pendingUrl;
    _pendingUrl = null;
    return url;
  }

  Future<void> _initialize() async {
    try {
      await queue.restore();
    } on DownloadException catch (e) {
      _startupError = e;
    }
    _pendingUrl = await bridge.takePendingSharedUrl();
    if (isDesktop && settings.captureEnabled) await _startCapture();
    _onQueueChanged();
  }

  Future<void> _startCapture() async {
    await _stopCapture();
    final server = CaptureServer(
      token: settings.captureToken,
      port: settings.capturePort,
      onStatus: _captureStatus,
      onRequest: (request) {
        addDownload(
          request.url,
          fileName: request.fileName,
          headers: {if (request.referer != null) 'Referer': request.referer!},
        );
      },
    );
    try {
      await server.start();
      _captureServer = server;
      _captureError = null;
    } on CaptureServerException catch (e) {
      _captureError = e;
    }
    notifyListeners();
  }

  Future<void> _stopCapture() async {
    await _captureServer?.stop();
    _captureServer = null;
  }

  void _onSharedUrl(String url) {
    if (_incomingUrls.hasListener) {
      _incomingUrls.add(url);
    } else {
      _pendingUrl = url;
    }
  }

  /// Geçersiz adreste [InvalidUrlException] fırlatır.
  DownloadTask addDownload(
    Uri url, {
    String? fileName,
    String? expectedSha256,
    Map<String, String> headers = const {},
    MediaOptions? media,
  }) {
    if (!isTorrentUri(url)) validateDownloadUri(url);
    // Eklentiden gelen video sayfaları web sayfası olarak kaydedilmesin.
    media ??= isMediaSupported && isLikelyMediaUrl(url)
        ? settings.mediaOptions
        : null;
    return _add(
      url,
      fileName: fileName,
      expectedSha256: expectedSha256,
      headers: headers,
      media: media,
    );
  }

  void _askNotificationOnce() {
    if (!_notificationAsked) {
      _notificationAsked = true;
      unawaited(bridge.requestNotificationPermission());
    }
  }

  DownloadTask _add(
    Uri url, {
    String? fileName,
    String? expectedSha256,
    Map<String, String> headers = const {},
    MediaOptions? media,
    bool paused = false,
  }) {
    _askNotificationOnce();
    return queue.add(
      paused: paused,
      DownloadRequest(
        url: url,
        directory: settings.downloadDirectory,
        fileName: fileName,
        segments: settings.segments,
        headers: headers,
        expectedSha256: expectedSha256,
        media: media,
      ),
    );
  }

  Future<void> pause(DownloadTask task) => queue.pause(task);
  void resume(DownloadTask task) => queue.resume(task);
  Future<void> cancel(DownloadTask task) => queue.cancel(task);
  Future<void> pauseAll() => queue.pauseAll();
  void resumeAll() => queue.resumeAll();

  Future<void> remove(DownloadTask task, {bool deleteFile = false}) =>
      queue.remove(task, deleteFile: deleteFile);

  Future<void> updateSettings(void Function(AppSettings) change) async {
    final beforeEnabled = settings.captureEnabled;
    final beforePort = settings.capturePort;
    final beforeToken = settings.captureToken;
    change(settings);
    queue.maxConcurrent = settings.maxConcurrent;
    queue.tuning = settings.tuning;
    await _saveSettings();
    final captureChanged =
        beforeEnabled != settings.captureEnabled ||
        beforePort != settings.capturePort ||
        beforeToken != settings.captureToken;
    if (isDesktop && captureChanged) {
      if (settings.captureEnabled) {
        await _startCapture();
      } else {
        await _stopCapture();
        _captureError = null;
      }
    }
    notifyListeners();
  }

  /// Kayıtlar sıraya alınır: aynı anda iki yazım geçici dosyada çakışır. Hata
  /// indirmeyi etkilemez, kullanıcıya bildirilir.
  Future<void> _saveSettings() {
    return _settingsWrite = _settingsWrite.then((_) async {
      try {
        await settings.save(settingsFile);
      } on FileSystemException catch (e) {
        _publishError = 'Ayarlar kaydedilemedi: ${e.message}';
        notifyListeners();
      }
    });
  }

  Future<void> regenerateCaptureToken() =>
      updateSettings((s) => s.captureToken = CaptureServer.generateToken());

  /// Masaüstünde dosyayı dosya yöneticisinde gösterir.
  Future<void> revealInFolder(String path) async {
    if (!isDesktop) return;
    final (String command, List<String> args) = Platform.isMacOS
        ? ('open', ['-R', path])
        : Platform.isWindows
        ? ('explorer', ['/select,', path])
        : ('xdg-open', [p.dirname(path)]);
    await Process.run(command, args);
  }

  void _onQueueChanged() {
    notifyListeners();
    if (Platform.isAndroid) {
      unawaited(_syncForeground());
      _publishCompleted();
    }
  }

  Future<void> _syncForeground() async {
    final active = tasks
        .where((t) => t.state.isActive || t.state == DownloadState.queued)
        .toList();
    if (active.isEmpty) {
      if (_foregroundRunning) {
        _foregroundRunning = false;
        _foregroundBlocked = false;
        await bridge.stopForeground();
      }
      return;
    }

    // Bildirim saniyede en fazla bir kez güncellenir.
    final now = DateTime.now();
    if (_foregroundRunning &&
        now.difference(_lastForegroundUpdate) < const Duration(seconds: 1)) {
      return;
    }
    _lastForegroundUpdate = now;

    final progress = active.map((t) => t.current).toList();
    final hasUnknown = progress.any((p) => p.totalBytes == null);
    final total = progress.fold<int>(0, (a, p) => a + (p.totalBytes ?? 0));
    final done = progress.fold<int>(0, (a, p) => a + p.downloadedBytes);
    final speed = progress.fold<double>(0, (a, p) => a + p.bytesPerSecond);
    final started = await bridge.updateForeground(
      title: active.length == 1
          ? (active.single.current.fileName ?? 'İndiriliyor')
          : '${active.length} indirme sürüyor',
      text: '${formatBytes(done)}  •  ${formatBytes(speed.round())}/sn',
      percent: hasUnknown || total == 0 ? null : (done * 100 ~/ total),
    );
    _foregroundRunning = started;
    if (_foregroundBlocked == started) {
      _foregroundBlocked = !started;
      notifyListeners();
    }
  }

  /// Android: biten dosyaları herkese açık İndirilenler'e taşır.
  void _publishCompleted() {
    for (final task in tasks) {
      if (task.state != DownloadState.completed) continue;
      if (!_publishAttempted.add(task.id)) continue;
      final path = task.current.filePath;
      final name = task.current.fileName;
      if (path == null || name == null) continue;
      if (Directory(path).existsSync()) {
        unawaited(_publishFolder(path));
      } else if (File(path).existsSync()) {
        unawaited(_publish(path, name, taskId: task.id));
      }
    }
  }

  /// Çok dosyalı torrentin dosyalarını tek tek aktarır, sonra klasörü siler.
  Future<void> _publishFolder(String path) async {
    final files = Directory(path)
        .listSync(recursive: true)
        .whereType<File>()
        .toList();
    for (final file in files) {
      if (!await _publish(file.path, p.basename(file.path))) return;
    }
    await Directory(path).delete(recursive: true);
    notifyListeners();
  }

  Future<bool> _publish(String path, String name, {String? taskId}) async {
    try {
      final uri = await bridge.publishToDownloads(path, name);
      if (taskId != null && uri != null) {
        _published[taskId] = uri;
        unawaited(_savePublished());
      }
      notifyListeners();
      return true;
    } on PlatformException catch (e) {
      _publishError = '$name İndirilenler klasörüne aktarılamadı: ${e.message}';
      notifyListeners();
      return false;
    }
  }

  /// Oynatma listesini okur ve her videoyu ayrı indirme olarak ekler. Liste kendi
  /// klasörüne iner. Eklenen öğe sayısını döndürür.
  /// Adres dosya değil web sayfası mı? Bilinemiyorsa false: indirme yine dosya olarak başlar,
  /// sayfa çıkarsa görev kendisi videoya geçer.
  Future<bool> isWebPage(Uri url) async {
    try {
      final probe = await probeUrl(
        url,
        timeout: const Duration(seconds: 10),
        proxy: settings.proxy,
      );
      return probe.contentType == 'text/html';
    } on DownloadException {
      return false;
    }
  }

  /// Tek bir videonun bilgisini ve gerçek kalitelerini sorgular.
  Future<MediaInfo> probeVideo(Uri url, {String? cookiesFile}) => probeMedia(
    url,
    locateMediaTools(),
    wholePlaylist: false,
    proxy: settings.proxy,
    cookiesFile: cookiesFile,
    timeout: const Duration(seconds: 60),
  );

  Future<int> addMediaPlaylist(Uri url, MediaOptions media) async {
    final info = await probeMedia(
      url,
      locateMediaTools(),
      proxy: settings.proxy,
    );
    if (!info.isPlaylist) {
      addDownload(url, media: media);
      return 1;
    }
    final folder = p.join(
      settings.downloadDirectory,
      sanitizeFileName(info.title),
    );
    for (final entry in info.entries) {
      queue.add(
        DownloadRequest(
          url: entry.url,
          directory: folder,
          fileName: null,
          segments: settings.segments,
          media: media,
        ),
      );
    }
    return info.entries.length;
  }

  File get _publishedFile =>
      File(p.join(settingsFile.parent.path, 'published.json'));

  static Future<Map<String, String>> _loadPublished(File file) async {
    try {
      if (!await file.exists()) return {};
      final json = jsonDecode(await file.readAsString());
      if (json is! Map<String, dynamic>) return {};
      return {
        for (final e in json.entries)
          if (e.value is String) e.key: e.value as String,
      };
    } on FormatException {
      return {};
    } on FileSystemException {
      return {};
    }
  }

  Future<void> _savePublished() async {
    // Listede olmayan görevlerin kayıtları taşınmaz.
    final ids = tasks.map((t) => t.id).toSet();
    _published.removeWhere((id, _) => !ids.contains(id));
    try {
      await _publishedFile.writeAsString(jsonEncode(_published), flush: true);
    } on FileSystemException catch (e) {
      debugPrint('published.json yazılamadı: ${e.message}');
    }
  }

  /// Android'de İndirilenler'e taşınan dosyanın content:// adresi.
  String? contentUriOf(DownloadTask task) => _published[task.id];

  /// Tamamlanan dosya hâlâ açılabilir mi (uygulama klasöründe veya İndirilenler'de)?
  bool hasLocalFile(DownloadTask task) {
    if (task.state != DownloadState.completed) return false;
    if (_published.containsKey(task.id)) return true;
    final path = task.current.filePath;
    return path != null && File(path).existsSync();
  }

  /// Dosyanın türü: yerleşik oynatıcı ve paylaşım için.
  static String? mimeTypeOf(String? name) {
    if (name == null) return null;
    final ext = p.extension(name).toLowerCase().replaceFirst('.', '');
    return switch (ext) {
      'mp4' || 'm4v' => 'video/mp4',
      'webm' => 'video/webm',
      'mkv' => 'video/x-matroska',
      'mov' => 'video/quicktime',
      '3gp' => 'video/3gpp',
      'mp3' => 'audio/mpeg',
      'm4a' || 'aac' => 'audio/mp4',
      'ogg' || 'opus' => 'audio/ogg',
      'flac' => 'audio/flac',
      'wav' => 'audio/wav',
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      'gif' => 'image/gif',
      'pdf' => 'application/pdf',
      'apk' => 'application/vnd.android.package-archive',
      'zip' => 'application/zip',
      _ => null,
    };
  }

  /// Yerleşik oynatıcıyla açılabilir mi? video_player'ın Windows ve Linux desteği yok.
  bool isPlayable(DownloadTask task) {
    if (!(Platform.isAndroid || Platform.isMacOS)) return false;
    final mime = mimeTypeOf(task.current.fileName ?? task.current.filePath);
    return hasLocalFile(task) &&
        mime != null &&
        (mime.startsWith('video/') || mime.startsWith('audio/'));
  }

  Future<void> shareDownload(DownloadTask task) async {
    if (task.state == DownloadState.completed && hasLocalFile(task)) {
      await bridge.shareFile(
        contentUri: contentUriOf(task),
        path: task.current.filePath,
        mime: mimeTypeOf(task.current.fileName),
      );
    } else {
      await bridge.shareText(task.request.url.toString());
    }
  }

  Future<void> openDownload(DownloadTask task) async {
    if (isDesktop) {
      final path = task.current.filePath;
      if (path == null) return;
      final command = Platform.isMacOS
          ? 'open'
          : Platform.isWindows
          ? 'explorer'
          : 'xdg-open';
      await Process.run(command, [path]);
      return;
    }
    await bridge.openFile(
      contentUri: contentUriOf(task),
      path: task.current.filePath,
      mime: mimeTypeOf(task.current.fileName),
    );
  }

  /// Görevi her durumda kaldırır: sürüyorsa iptal eder, [deleteFile] ise İndirilenler'deki
  /// kopya dahil dosyayı da siler.
  Future<void> deleteDownload(
    DownloadTask task, {
    bool deleteFile = false,
  }) async {
    if (!task.state.isTerminal) await queue.cancel(task);
    final uri = _published.remove(task.id);
    if (deleteFile && uri != null) await bridge.deleteContent(uri);
    await queue.remove(task, deleteFile: deleteFile);
    unawaited(_savePublished());
  }

  /// Tamamlanan, iptal edilen ve başarısız görevleri listeden kaldırır; dosyalar kalır.
  Future<int> clearFinished({bool includeFailed = false}) async {
    final finished = tasks
        .where(
          (t) =>
              t.state == DownloadState.completed ||
              t.state == DownloadState.canceled ||
              (includeFailed && t.state == DownloadState.failed),
        )
        .toList();
    for (final task in finished) {
      _published.remove(task.id);
      await queue.remove(task);
    }
    unawaited(_savePublished());
    return finished.length;
  }

  Directory get _cookieDir =>
      Directory(p.join(settingsFile.parent.path, 'cookies'));

  /// Tarayıcının [page] için tuttuğu çerezleri yt-dlp'nin okuyacağı dosyaya yazar.
  /// Ayar kapalıysa veya çerez yoksa null. Dosya uygulamanın özel klasöründedir.
  Future<String?> cookiesFileFor(Uri page) async {
    if (!settings.useBrowserCookies) return null;
    final header = await bridge.cookiesFor(page);
    if (header == null) return null;
    final host = page.host.toLowerCase().replaceFirst(
      RegExp(r'^(www|m)\.'),
      '',
    );
    await _cookieDir.create(recursive: true);
    final file = File(p.join(_cookieDir.path, '${sanitizeFileName(host)}.txt'));
    await file.writeAsString(netscapeCookies(page.host, header), flush: true);
    return file.path;
  }

  /// Gizlilik: video indirmeleri için yazılan çerez dosyalarını siler.
  Future<void> deleteCookieFiles() async {
    try {
      if (await _cookieDir.exists()) await _cookieDir.delete(recursive: true);
    } on FileSystemException catch (e) {
      debugPrint('Çerez dosyaları silinemedi: ${e.message}');
    }
  }

  /// Tarayıcıdan gelen indirme. Dosyalar sayfanın adresi (Referer) ve oturum çerezleriyle,
  /// videolar çerez dosyasıyla indirilir. [paused] ise listeye eklenir, başlamaz.
  Future<DownloadTask> addFromBrowser(
    Uri url, {
    Uri? page,
    MediaOptions? media,
    String? fileName,
    String? userAgent,
    bool paused = false,
  }) async {
    validateDownloadUri(url);
    if (media != null) {
      final cookies = await cookiesFileFor(page ?? url);
      media = cookies == null ? media : media.copyWith(cookiesFile: cookies);
    }
    final headers = <String, String>{
      if (page != null) 'Referer': page.toString(),
      'User-Agent': ?userAgent,
    };
    if (media == null && settings.useBrowserCookies) {
      final cookie = await bridge.cookiesFor(url);
      if (cookie != null) headers['Cookie'] = cookie;
    }
    return _add(
      url,
      fileName: fileName,
      headers: headers,
      media: media,
      paused: paused,
    );
  }

  Map<String, Object?> _captureStatus() {
    var active = 0;
    var queued = 0;
    var completed = 0;
    var failed = 0;
    var totalSpeed = 0.0;
    for (final task in tasks) {
      final state = task.state;
      if (state.isActive) {
        active++;
        totalSpeed += task.current.bytesPerSecond;
      } else if (state == DownloadState.queued) {
        queued++;
      } else if (state == DownloadState.completed) {
        completed++;
      } else if (state == DownloadState.failed) {
        failed++;
      }
    }
    final summaryTasks = [
      for (final task in tasks.where((t) => t.state.isActive || t.state == DownloadState.queued).take(5))
        {
          'id': task.id,
          'fileName': task.current.fileName ?? task.request.url.pathSegments.lastOrNull ?? 'download',
          'state': task.state.name,
          'downloadedBytes': task.current.downloadedBytes,
          'totalBytes': task.current.totalBytes,
          'bytesPerSecond': task.current.bytesPerSecond,
          'etaSeconds': task.current.eta?.inSeconds,
        },
    ];
    return {
      'active': active,
      'queued': queued,
      'completed': completed,
      'failed': failed,
      'totalSpeedBytes': totalSpeed.round(),
      'tasks': summaryTasks,
    };
  }

  /// Aynı URL için aktif/kayıtlı (iptal edilmemiş) indirme varsa döndürür.
  DownloadTask? findDuplicate(Uri url) => queue.findByUrl(url);

  /// Instagram hikayelerini oturum/çerez kullanmadan yalnızca herkese açık izinli
  /// erişim varsa listelemeyi dener. Platform giriş isterse dürüst hata fırlatır.
  Future<MediaInfo> probePublicStories(String username) async {
    final url = instagramStoriesUrl(username);
    try {
      return await probeMedia(
        url,
        locateMediaTools(),
        proxy: settings.proxy,
        timeout: const Duration(seconds: 45),
      );
    } on DownloadException catch (e) {
      final lower = e.message.toLowerCase();
      if (lower.contains('login') ||
          lower.contains('log in') ||
          lower.contains('sign in') ||
          lower.contains('oturum') ||
          lower.contains('giriş') ||
          lower.contains('401') ||
          lower.contains('403') ||
          lower.contains('cookies')) {
        throw const MediaDownloadException(instagramPublicLoginRequiredMessage);
      }
      rethrow;
    }
  }

  /// Instagram hikayelerini kullanıcının tarayıcıdaki oturumuyla listeler.
  Future<MediaInfo> probeStories(String username) async {
    final url = instagramStoriesUrl(username);
    final cookies = await cookiesFileFor(url);
    if (cookies == null) {
      throw const MediaDownloadException(instagramLoginMessage);
    }
    return probeMedia(
      url,
      locateMediaTools(),
      proxy: settings.proxy,
      cookiesFile: cookies,
      timeout: const Duration(seconds: 90),
    );
  }

  /// Seçilen hikaye öğelerini indirme listesine ekler. Videolar yt-dlp ile sırası
  /// verilerek, görüntüler doğrudan dosya olarak iner.
  Future<int> addStories(String username, List<MediaItem> items) async {
    final url = instagramStoriesUrl(username);
    final cookies = await cookiesFileFor(url);
    final folder = p.join(
      settings.downloadDirectory,
      sanitizeFileName('Instagram - $username'),
    );
    var added = 0;
    for (final item in items) {
      if (item.isVideo) {
        queue.add(
          DownloadRequest(
            url: url,
            directory: folder,
            segments: settings.segments,
            media: MediaOptions(cookiesFile: cookies, playlistItem: item.index),
          ),
        );
      } else if (item.imageUrl case final image?) {
        final imageUri = Uri.parse(image);
        final ext = p.extension(imageUri.path).isEmpty
            ? '.jpg'
            : p.extension(imageUri.path);
        queue.add(
          DownloadRequest(
            url: imageUri,
            directory: folder,
            fileName: sanitizeFileName('${username}_${item.id}$ext'),
            segments: 1,
            headers: {'Referer': 'https://www.instagram.com/'},
          ),
        );
      } else {
        continue;
      }
      added++;
    }
    _askNotificationOnce();
    return added;
  }

  /// Seçilen `.torrent` dosyasını uygulama klasörüne kopyalar: kaynak silinse veya
  /// geçici olsa da indirme uygulama yeniden açıldığında sürebilir.
  Future<Uri> importTorrentFile(String path) async {
    final folder = Directory(p.join(settingsFile.parent.path, 'torrents'));
    await folder.create(recursive: true);
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final copy = await File(
      path,
    ).copy(p.join(folder.path, '$stamp-${sanitizeFileName(p.basename(path))}'));
    return copy.uri;
  }

  /// Uygulama kapanırken: indirmeleri güvenle durdurur, listeyi kaydeder.
  Future<void> shutdown() async {
    await _stopCapture();
    await queue.dispose();
    if (_foregroundRunning) await bridge.stopForeground();
  }

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    unawaited(_incomingUrls.close());
    unawaited(_browserRequests.close());
    super.dispose();
  }
}

/// Instagram oturumu tarayıcıda açılmamışsa gösterilir.
const String instagramLoginMessage =
    'Hikayeleri görmek için önce uygulamanın tarayıcısında Instagram\'a '
    'giriş yapın.';

/// Hesapsız/oturumsuz denemede platform giriş zorunlu tutarsa gösterilir.
const String instagramPublicLoginRequiredMessage =
    'Instagram bu hikaye için giriş yapılmasını zorunlu tutuyor. Oturumsuz '
    'erişim garanti edilmez; isteğe bağlı olarak tarayıcıda giriş yapıp '
    '"Oturumlu" kipini kullanabilirsiniz.';

/// Kullanıcı adı, profil veya hikaye adresinden hikaye listesinin adresi.
Uri instagramStoriesUrl(String input) =>
    Uri.parse('https://www.instagram.com/stories/${instagramUsername(input)}/');

/// "@ad", "ad", profil veya hikaye bağlantısından kullanıcı adını çıkarır; geçersizse
/// [FormatException].
String instagramUsername(String input) {
  var text = input.trim();
  final uri = Uri.tryParse(text);
  if (uri != null && uri.host.toLowerCase().contains('instagram.com')) {
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segments.isNotEmpty && segments.first == 'stories') {
      segments.removeAt(0);
    }
    text = segments.isEmpty ? '' : segments.first;
  }
  text = text.replaceFirst(RegExp(r'^@'), '').toLowerCase();
  if (!RegExp(r'^[a-z0-9._]{1,30}$').hasMatch(text)) {
    throw const FormatException('Geçerli bir Instagram kullanıcı adı girin');
  }
  return text;
}
