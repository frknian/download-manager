import 'dart:io';

import 'package:path/path.dart' as p;

import 'models.dart';

/// Toplu indirme için ayrıştırılmış sonuç.
class BatchUrlParseResult {
  const BatchUrlParseResult({
    required this.urls,
    required this.invalidCount,
    required this.duplicateCount,
  });

  final List<Uri> urls;
  final int invalidCount;
  final int duplicateCount;
}

/// Çok satırlı metinden geçerli, tekilleştirilmiş http/https/magnet URL'lerini ayıklar.
/// `#` ile başlayan yorum satırları ve boş satırlar atlanır.
BatchUrlParseResult parseBatchUrls(String input) {
  final seen = <String>{};
  final urls = <Uri>[];
  var invalidCount = 0;
  var duplicateCount = 0;

  for (final rawLine in input.split(RegExp(r'[\r\n]+'))) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final uri = Uri.tryParse(line);
    final isWeb = uri != null &&
        (uri.isScheme('http') || uri.isScheme('https')) &&
        uri.host.isNotEmpty;
    if (uri == null || (!isWeb && !isTorrentUri(uri))) {
      invalidCount++;
      continue;
    }
    final key = uri.toString();
    if (!seen.add(key)) {
      duplicateCount++;
      continue;
    }
    urls.add(uri);
  }
  return BatchUrlParseResult(
    urls: urls,
    invalidCount: invalidCount,
    duplicateCount: duplicateCount,
  );
}

/// Dosya kategorisi (liste filtreleme ve düzenleme için).
enum DownloadCategory {
  video('Video'),
  audio('Audio'),
  document('Documents'),
  archive('Archives'),
  software('Software'),
  image('Images'),
  torrent('Torrents'),
  other('Other');

  const DownloadCategory(this.label);
  final String label;
}

/// Dosya adı ve görev türüne göre kategori çıkarır.
DownloadCategory classifyDownloadCategory(
  String? fileName, {
  bool isTorrent = false,
  bool isMedia = false,
}) {
  if (isTorrent) return DownloadCategory.torrent;
  final ext = fileName == null
      ? ''
      : p.extension(fileName).toLowerCase().replaceFirst('.', '');
  switch (ext) {
    case 'mp4' || 'mkv' || 'webm' || 'avi' || 'mov' || 'm4v' || 'flv' || '3gp':
      return DownloadCategory.video;
    case 'mp3' || 'm4a' || 'aac' || 'flac' || 'wav' || 'ogg' || 'opus':
      return DownloadCategory.audio;
    case 'pdf' ||
          'epub' ||
          'mobi' ||
          'doc' ||
          'docx' ||
          'xls' ||
          'xlsx' ||
          'ppt' ||
          'pptx' ||
          'odt' ||
          'csv' ||
          'txt':
      return DownloadCategory.document;
    case 'zip' || 'rar' || '7z' || 'tar' || 'gz' || 'bz2' || 'xz':
      return DownloadCategory.archive;
    case 'apk' || 'xapk' || 'exe' || 'msi' || 'dmg' || 'pkg' || 'deb' || 'rpm' || 'iso':
      return DownloadCategory.software;
    case 'jpg' || 'jpeg' || 'png' || 'gif' || 'webp' || 'heic' || 'svg':
      return DownloadCategory.image;
    case 'torrent':
      return DownloadCategory.torrent;
    default:
      return isMedia ? DownloadCategory.video : DownloadCategory.other;
  }
}

/// İndirme klasöründeki kullanılabilir disk alanını (bayt) en iyi çabayla sorgular.
/// Desteklenmeyen platformlarda veya hata durumunda null döner, indirmeyi engellemez.
Future<int?> availableDiskBytes(String directory) async {
  try {
    final target = Directory(directory);
    final checkPath = await target.exists() ? target.path : target.parent.path;
    if (Platform.isMacOS || Platform.isLinux || Platform.isAndroid) {
      final result = await Process.run('df', ['-k', checkPath]);
      if (result.exitCode != 0) return null;
      final lines = result.stdout
          .toString()
          .trim()
          .split('\n')
          .where((l) => l.trim().isNotEmpty)
          .toList();
      if (lines.length < 2) return null;
      final parts = lines.last.trim().split(RegExp(r'\s+'));
      if (parts.length < 4) return null;
      final availKiB = int.tryParse(parts[3]);
      return availKiB == null ? null : availKiB * 1024;
    }
  } on Object {
    return null;
  }
  return null;
}
