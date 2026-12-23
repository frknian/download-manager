import 'dart:convert';
import 'dart:io';

import 'package:dm_core/dm_core.dart';
import 'package:flutter/foundation.dart';

/// Ziyaret edilen veya kaydedilen bir sayfa.
@immutable
class PageEntry {
  const PageEntry({required this.url, required this.title, required this.time});

  factory PageEntry.fromJson(Map<String, dynamic> json) => PageEntry(
    url: json['url'] as String,
    title: json['title'] as String? ?? '',
    time: DateTime.fromMillisecondsSinceEpoch(json['time'] as int? ?? 0),
  );

  final String url;
  final String title;
  final DateTime time;

  String get displayTitle => title.trim().isEmpty ? url : title;

  Map<String, dynamic> toJson() => {
    'url': url,
    'title': title,
    'time': time.millisecondsSinceEpoch,
  };
}

/// Tarayıcı geçmişi ve yer imleri; uygulama destek klasöründe JSON olarak durur.
class BrowserStore extends ChangeNotifier {
  BrowserStore(this.file);

  /// Geçmiş bu sayıyı aşınca en eskiler silinir.
  static const int maxHistory = 1000;

  final File file;
  final List<PageEntry> _history = [];
  final List<PageEntry> _bookmarks = [];
  final List<String> _openTabs = [];
  Future<void> _write = Future.value();

  /// En yeni önce.
  List<PageEntry> get history => List.unmodifiable(_history);
  List<PageEntry> get bookmarks => List.unmodifiable(_bookmarks);

  /// Yeniden açılışta geri yüklenecek (gizli olmayan) sekme adresleri.
  List<String> get openTabs => List.unmodifiable(_openTabs);

  static Future<BrowserStore> load(File file) async {
    final store = BrowserStore(file);
    try {
      if (await file.exists()) {
        final json = jsonDecode(await file.readAsString());
        if (json is Map<String, dynamic>) {
          store._history.addAll(_entries(json['history']));
          store._bookmarks.addAll(_entries(json['bookmarks']));
          final rawTabs = json['openTabs'];
          if (rawTabs is List) {
            for (final url in rawTabs) {
              if (url is String && _isWebAddress(url)) {
                store._openTabs.add(url);
              }
            }
          }
        }
      }
    } on FormatException {
      // Bozuk dosya: boş başlanır, bir sonraki kayıt üzerine yazar.
    } on FileSystemException {
      // Okunamayan dosya tarayıcıyı engellemesin.
    }
    return store;
  }

  static Iterable<PageEntry> _entries(Object? raw) sync* {
    if (raw is! List) return;
    for (final item in raw) {
      if (item is Map<String, dynamic> && item['url'] is String) {
        yield PageEntry.fromJson(item);
      }
    }
  }

  /// Aynı adres art arda gelirse (yenileme, başlık güncellemesi) tek kayıt tutulur.
  void recordVisit(String url, String title, {DateTime? at}) {
    if (!_isWebAddress(url)) return;
    final time = at ?? DateTime.now();
    if (_history.isNotEmpty && _history.first.url == url) {
      _history[0] = PageEntry(
        url: url,
        title: title.isEmpty ? _history.first.title : title,
        time: time,
      );
    } else {
      _history.insert(0, PageEntry(url: url, title: title, time: time));
      if (_history.length > maxHistory) _history.removeLast();
    }
    _changed();
  }

  void removeHistory(PageEntry entry) {
    _history.remove(entry);
    _changed();
  }

  /// [since] verilirse yalnızca o andan sonraki kayıtlar silinir.
  void clearHistory({DateTime? since}) {
    if (since == null) {
      _history.clear();
    } else {
      _history.removeWhere((e) => !e.time.isBefore(since));
    }
    _changed();
  }

  bool isBookmarked(String url) => _bookmarks.any((b) => b.url == url);

  /// Yer imi varsa kaldırır, yoksa ekler; yeni durumu döndürür.
  bool toggleBookmark(String url, String title) {
    final index = _bookmarks.indexWhere((b) => b.url == url);
    if (index >= 0) {
      _bookmarks.removeAt(index);
      _changed();
      return false;
    }
    _bookmarks.insert(
      0,
      PageEntry(url: url, title: title, time: DateTime.now()),
    );
    _changed();
    return true;
  }

  void removeBookmark(PageEntry entry) {
    _bookmarks.remove(entry);
    _changed();
  }

  void clearBookmarks() {
    _bookmarks.clear();
    _changed();
  }

  /// Açık (gizli olmayan) sekmeleri kaydeder; gizli sekmeler asla diske yazılmaz.
  void saveOpenTabs(Iterable<String> urls) {
    final filtered = urls.where(_isWebAddress).take(20).toList();
    if (listEquals(_openTabs, filtered)) return;
    _openTabs
      ..clear()
      ..addAll(filtered);
    _changed();
  }

  static bool _isWebAddress(String url) {
    final uri = Uri.tryParse(url);
    return uri != null && (uri.isScheme('http') || uri.isScheme('https'));
  }

  void _changed() {
    notifyListeners();
    _write = _write.then((_) => _save());
  }

  /// Bekleyen yazımlar bitince tamamlanır (testler ve kapanış için).
  Future<void> flush() => _write;

  Future<void> _save() async {
    try {
      await file.parent.create(recursive: true);
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(
        jsonEncode({
          'history': [for (final e in _history) e.toJson()],
          'bookmarks': [for (final e in _bookmarks) e.toJson()],
          'openTabs': _openTabs,
        }),
        flush: true,
      );
      await retryFileOperation(() => tmp.rename(file.path));
    } on FileSystemException catch (e) {
      debugPrint('Tarayıcı verisi kaydedilemedi: ${e.message}');
    }
  }
}

/// Adres çubuğuna yazılanı adrese çevirir: adres gibi görünmüyorsa aramadır.
Uri resolveAddressInput(String input, Uri Function(String) search) {
  final text = input.trim();
  final parsed = Uri.tryParse(text);
  if (parsed != null &&
      (parsed.isScheme('http') || parsed.isScheme('https')) &&
      parsed.host.isNotEmpty) {
    return parsed;
  }
  final looksLikeHost =
      !text.contains(' ') &&
      RegExp(r'^[\w-]+(\.[\w-]+)+(:\d+)?(/.*)?$').hasMatch(text);
  if (looksLikeHost) {
    final uri = Uri.tryParse('https://$text');
    if (uri != null) return uri;
  }
  return search(text);
}

/// Bağlantı bir sayfa değil indirilecek dosya mı? Uzantıya bakar.
bool looksLikeFileUrl(Uri uri) {
  final path = uri.path.toLowerCase();
  final dot = path.lastIndexOf('.');
  if (dot < 0 || dot < path.lastIndexOf('/')) return false;
  const extensions = {
    'zip',
    'rar',
    '7z',
    'tar',
    'gz',
    'bz2',
    'xz',
    'apk',
    'xapk',
    'exe',
    'msi',
    'dmg',
    'pkg',
    'deb',
    'rpm',
    'iso',
    'img',
    'bin',
    'pdf',
    'epub',
    'mobi',
    'doc',
    'docx',
    'xls',
    'xlsx',
    'ppt',
    'pptx',
    'odt',
    'csv',
    'mp4',
    'mkv',
    'webm',
    'avi',
    'mov',
    'm4v',
    'flv',
    '3gp',
    'mp3',
    'm4a',
    'aac',
    'flac',
    'wav',
    'ogg',
    'opus',
    'torrent',
    'jpg',
    'jpeg',
    'png',
    'gif',
    'webp',
    'heic',
  };
  return extensions.contains(path.substring(dot + 1));
}
