import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'exceptions.dart';
import 'file_name.dart';
import 'probe.dart';

/// Detected browser media kind.
enum DetectedMediaKind { video, audio, image, hls, dash, file }

/// Normalized media candidate returned by DOM scanning, header probing, or
/// HLS/DASH manifest parsing.
class DetectedMediaItem {
  const DetectedMediaItem({
    required this.url,
    required this.kind,
    this.title,
    this.format,
    this.height,
    this.width,
    this.sizeBytes,
    this.isSizeEstimated = false,
    this.durationSeconds,
    this.bandwidthBps,
    this.hasSeparateAudio = false,
    this.isDrmProtected = false,
    this.drmReason,
    this.posterUrl,
  });

  final Uri url;
  final DetectedMediaKind kind;
  final String? title;
  final String? format;
  final int? height;
  final int? width;
  final int? sizeBytes;
  final bool isSizeEstimated;
  final double? durationSeconds;
  final int? bandwidthBps;
  final bool hasSeparateAudio;
  final bool isDrmProtected;
  final String? drmReason;
  final Uri? posterUrl;

  /// Human-readable group heading (e.g. `1080p`, `720p`, `Ses`, `Görsel`).
  String get resolutionGroup {
    if (isDrmProtected) return 'DRM Korumalı';
    if (kind == DetectedMediaKind.audio) return 'Ses';
    if (kind == DetectedMediaKind.image) return 'Görsel';
    if (height != null && height! > 0) return '${height}p';
    if (kind == DetectedMediaKind.hls || kind == DetectedMediaKind.dash) {
      return 'Akış';
    }
    return kind == DetectedMediaKind.video ? 'Video' : 'Dosya';
  }

  /// Display title falling back to the URL file name or host.
  String get displayTitle {
    final trimmed = title?.trim();
    if (trimmed != null && trimmed.isNotEmpty) return trimmed;
    final last = url.pathSegments.where((s) => s.isNotEmpty).lastOrNull;
    if (last != null) {
      return Uri.decodeComponent(last);
    }
    return url.host;
  }

  /// Display label for size: exact, estimated, or unknown.
  String get sizeLabel {
    if (sizeBytes == null || sizeBytes! <= 0) return 'Boyut bilinmiyor';
    final formatted = _formatBytesCompact(sizeBytes!);
    return isSizeEstimated ? '~$formatted (Tahmin)' : formatted;
  }

  /// Sort rank for resolution descending (higher first).
  int get _kindRank => switch (kind) {
        DetectedMediaKind.video => 4,
        DetectedMediaKind.hls => 4,
        DetectedMediaKind.dash => 4,
        DetectedMediaKind.audio => 3,
        DetectedMediaKind.image => 2,
        DetectedMediaKind.file => 1,
      };

  int get _metadataScore =>
      (title != null && title!.isNotEmpty ? 2 : 0) +
      (format != null && format!.isNotEmpty ? 1 : 0) +
      (height != null ? 3 : 0) +
      (width != null ? 1 : 0) +
      (sizeBytes != null && !isSizeEstimated ? 3 : (sizeBytes != null ? 1 : 0)) +
      (durationSeconds != null ? 1 : 0) +
      (posterUrl != null ? 1 : 0) +
      (hasSeparateAudio ? 1 : 0);

  DetectedMediaItem mergeWith(DetectedMediaItem other) {
    final primary = _metadataScore >= other._metadataScore ? this : other;
    final fallback = identical(primary, this) ? other : this;
    final exactSize = !primary.isSizeEstimated && primary.sizeBytes != null
        ? primary.sizeBytes
        : (!fallback.isSizeEstimated && fallback.sizeBytes != null
            ? fallback.sizeBytes
            : primary.sizeBytes ?? fallback.sizeBytes);
    final estimated = exactSize == null
        ? false
        : (primary.sizeBytes == exactSize
            ? primary.isSizeEstimated
            : fallback.isSizeEstimated);
    return DetectedMediaItem(
      url: primary.url,
      kind: primary.kind,
      title: (primary.title?.trim().isNotEmpty == true)
          ? primary.title
          : fallback.title,
      format: primary.format ?? fallback.format,
      height: primary.height ?? fallback.height,
      width: primary.width ?? fallback.width,
      sizeBytes: exactSize,
      isSizeEstimated: estimated,
      durationSeconds: primary.durationSeconds ?? fallback.durationSeconds,
      bandwidthBps: primary.bandwidthBps ?? fallback.bandwidthBps,
      hasSeparateAudio: primary.hasSeparateAudio || fallback.hasSeparateAudio,
      isDrmProtected: primary.isDrmProtected || fallback.isDrmProtected,
      drmReason: primary.drmReason ?? fallback.drmReason,
      posterUrl: primary.posterUrl ?? fallback.posterUrl,
    );
  }
}

/// Known DRM system UUIDs / markers in HLS and DASH manifests.
const _drmMarkers = [
  'sample-aes',
  'sample-aes-ctr',
  'sample-aes-cenc',
  'com.apple.streamingkeydelivery',
  'edef8ba9-79d6-4ace-a3c8-27dcd51d21ed', // Widevine
  '9a04f079-9840-4286-ab92-e65be0885f95', // PlayReady
  'urn:uuid:edef8ba9-79d6-4ace-a3c8-27dcd51d21ed',
  'urn:uuid:9a04f079-9840-4286-ab92-e65be0885f95',
  'skd://',
];

bool _hasHlsDrm(String body) {
  final lower = body.toLowerCase();
  for (final line in lower.split('\n')) {
    final trimmed = line.trim();
    if (!trimmed.startsWith('#ext-x-key') &&
        !trimmed.startsWith('#ext-x-session-key')) {
      continue;
    }
    if (_drmMarkers.any(trimmed.contains)) return true;
  }
  return false;
}

/// Parses an HLS `.m3u8` master or media playlist into quality candidates.
/// Rejects DRM-protected manifests safely by marking `isDrmProtected: true`.
List<DetectedMediaItem> parseHlsManifest(
  Uri manifestUrl,
  String body, {
  String? title,
}) {
  if (_hasHlsDrm(body)) {
    return [
      DetectedMediaItem(
        url: manifestUrl,
        kind: DetectedMediaKind.hls,
        title: title,
        format: 'HLS',
        isDrmProtected: true,
        drmReason: 'HLS akışı DRM ile şifrelenmiş; indirilemez.',
      ),
    ];
  }

  final lines = const LineSplitter().convert(body);
  final hasSeparateAudio = lines.any(
    (line) =>
        line.toUpperCase().startsWith('#EXT-X-MEDIA:') &&
        line.toUpperCase().contains('TYPE=AUDIO'),
  );

  final variants = <DetectedMediaItem>[];
  double totalDuration = 0;
  var hasInf = false;

  for (var i = 0; i < lines.length; i++) {
    final line = lines[i].trim();
    if (line.startsWith('#EXTINF:')) {
      hasInf = true;
      final raw = line.substring('#EXTINF:'.length).split(',').first.trim();
      final seconds = double.tryParse(raw);
      if (seconds != null && seconds > 0) totalDuration += seconds;
      continue;
    }
    if (!line.startsWith('#EXT-X-STREAM-INF:')) continue;

    final attrs = line.substring('#EXT-X-STREAM-INF:'.length);
    final resMatch = RegExp(r'RESOLUTION=(\d+)x(\d+)').firstMatch(attrs);
    final bwMatch = RegExp(r'BANDWIDTH=(\d+)').firstMatch(attrs);
    final width = resMatch != null ? int.tryParse(resMatch.group(1)!) : null;
    final height = resMatch != null ? int.tryParse(resMatch.group(2)!) : null;
    final bandwidth = bwMatch != null ? int.tryParse(bwMatch.group(1)!) : null;

    Uri? variantUri;
    for (var j = i + 1; j < lines.length; j++) {
      final candidate = lines[j].trim();
      if (candidate.isEmpty) continue;
      if (candidate.startsWith('#')) break;
      final resolved = manifestUrl.resolve(candidate);
      if (resolved.isScheme('http') || resolved.isScheme('https')) {
        variantUri = resolved;
      }
      i = j;
      break;
    }
    if (variantUri == null) continue;

    variants.add(
      DetectedMediaItem(
        url: variantUri,
        kind: DetectedMediaKind.hls,
        title: title,
        format: 'HLS',
        width: width,
        height: height,
        bandwidthBps: bandwidth,
        hasSeparateAudio: hasSeparateAudio,
      ),
    );
  }

  if (variants.isNotEmpty) {
    return dedupeAndSortMedia(variants);
  }

  if (hasInf) {
    return [
      DetectedMediaItem(
        url: manifestUrl,
        kind: DetectedMediaKind.hls,
        title: title,
        format: 'HLS',
        durationSeconds: totalDuration > 0 ? totalDuration : null,
        hasSeparateAudio: hasSeparateAudio,
      ),
    ];
  }

  return [
    DetectedMediaItem(
      url: manifestUrl,
      kind: DetectedMediaKind.hls,
      title: title,
      format: 'HLS',
      hasSeparateAudio: hasSeparateAudio,
    ),
  ];
}

/// Parses a DASH `.mpd` manifest into quality candidates.
/// Rejects manifests with `<ContentProtection` or `cenc:pssh`.
List<DetectedMediaItem> parseDashManifest(
  Uri manifestUrl,
  String body, {
  String? title,
}) {
  final lower = body.toLowerCase();
  if (lower.contains('<contentprotection') ||
      lower.contains('cenc:pssh') ||
      _drmMarkers.any(lower.contains)) {
    return [
      DetectedMediaItem(
        url: manifestUrl,
        kind: DetectedMediaKind.dash,
        title: title,
        format: 'DASH',
        isDrmProtected: true,
        drmReason: 'DASH akışı DRM (ContentProtection) ile korunuyor; indirilemez.',
      ),
    ];
  }

  final hasSeparateAudio = RegExp(
    r'<AdaptationSet[^>]+(?:contentType="audio"|mimeType="audio/)',
    caseSensitive: false,
  ).hasMatch(body);

  final durationMatch = RegExp(
    r'mediaPresentationDuration="PT(?:(\d+)H)?(?:(\d+)M)?(?:([\d.]+)S)?"',
    caseSensitive: false,
  ).firstMatch(body);
  double? durationSeconds;
  if (durationMatch != null) {
    final h = double.tryParse(durationMatch.group(1) ?? '0') ?? 0;
    final m = double.tryParse(durationMatch.group(2) ?? '0') ?? 0;
    final s = double.tryParse(durationMatch.group(3) ?? '0') ?? 0;
    final total = h * 3600 + m * 60 + s;
    if (total > 0) durationSeconds = total;
  }

  final items = <DetectedMediaItem>[];
  final repRegex = RegExp(r'<Representation\b([^>]*)>', caseSensitive: false);
  for (final match in repRegex.allMatches(body)) {
    final attrs = match.group(1) ?? '';
    final mimeMatch = RegExp(r'mimeType="([^"]+)"', caseSensitive: false)
        .firstMatch(attrs);
    final mime = mimeMatch?.group(1)?.toLowerCase() ?? '';
    final isAudio = mime.startsWith('audio/');
    final widthMatch =
        RegExp(r'\bwidth="(\d+)"', caseSensitive: false).firstMatch(attrs);
    final heightMatch =
        RegExp(r'\bheight="(\d+)"', caseSensitive: false).firstMatch(attrs);
    final bwMatch =
        RegExp(r'\bbandwidth="(\d+)"', caseSensitive: false).firstMatch(attrs);
    final width = widthMatch != null ? int.tryParse(widthMatch.group(1)!) : null;
    final height =
        heightMatch != null ? int.tryParse(heightMatch.group(1)!) : null;
    final bandwidth = bwMatch != null ? int.tryParse(bwMatch.group(1)!) : null;
    final estimatedBytes = (bandwidth != null && durationSeconds != null)
        ? ((bandwidth / 8.0) * durationSeconds).round()
        : null;

    if (!isAudio && height == null) continue;
    items.add(
      DetectedMediaItem(
        url: manifestUrl,
        kind: isAudio ? DetectedMediaKind.audio : DetectedMediaKind.dash,
        title: title,
        format: isAudio ? 'AUDIO/DASH' : 'DASH',
        width: width,
        height: height,
        bandwidthBps: bandwidth,
        sizeBytes: estimatedBytes,
        isSizeEstimated: estimatedBytes != null,
        durationSeconds: durationSeconds,
        hasSeparateAudio: !isAudio && hasSeparateAudio,
      ),
    );
  }

  if (items.isNotEmpty) {
    // Keep one entry per unique height / audio kind because DASH representations
    // share the same manifest URL.
    final byKey = <String, DetectedMediaItem>{};
    for (final item in items) {
      final key = '${item.kind.name}:${item.height ?? 0}';
      final prev = byKey[key];
      if (prev == null ||
          (item.bandwidthBps ?? 0) > (prev.bandwidthBps ?? 0)) {
        byKey[key] = item;
      }
    }
    return _sortMedia(byKey.values.toList());
  }

  return [
    DetectedMediaItem(
      url: manifestUrl,
      kind: DetectedMediaKind.dash,
      title: title,
      format: 'DASH',
      durationSeconds: durationSeconds,
      hasSeparateAudio: hasSeparateAudio,
    ),
  ];
}

/// Probes a candidate URL safely using [openUrlFollowingRedirects] (preserving
/// cross-origin / `https://` -> `http://` credential shedding) and expands
/// HLS/DASH manifests (capped at 512 KiB).
Future<List<DetectedMediaItem>> inspectMediaCandidate(
  Uri url, {
  Map<String, String> headers = const {},
  Duration timeout = const Duration(seconds: 10),
  String? proxy,
  String? title,
}) async {
  validateDownloadUri(url);
  final pathLower = url.path.toLowerCase();
  final looksHls = pathLower.endsWith('.m3u8');
  final looksDash = pathLower.endsWith('.mpd');

  final client = HttpClient()
    ..autoUncompress = true
    ..connectionTimeout = timeout;
  if (proxy != null) client.findProxy = (_) => 'PROXY $proxy';
  try {
    final sent = await openUrlFollowingRedirects(
      client,
      looksHls || looksDash ? 'GET' : 'HEAD',
      url,
      headers: headers,
      timeout: timeout,
    );
    final status = sent.response.statusCode;
    final contentType =
        sent.response.headers.contentType?.mimeType.toLowerCase() ?? '';
    final contentDisposition =
        sent.response.headers.value('content-disposition');
    final size = sent.response.contentLength > 0
        ? sent.response.contentLength
        : null;

    final isHls = looksHls ||
        contentType.contains('mpegurl') ||
        contentType == 'application/x-mpegurl';
    final isDash = looksDash || contentType == 'application/dash+xml';

    if ((isHls || isDash) && status >= 200 && status < 300) {
      final text = await _readBoundedUtf8(sent.response, maxBytes: 512 * 1024);
      if (isHls) return parseHlsManifest(sent.finalUri, text, title: title);
      return parseDashManifest(sent.finalUri, text, title: title);
    }

    await sent.response.drain<void>();
    final resolvedName = _nameFromDisposition(contentDisposition) ?? title;
    final kind = _kindFromMimeOrPath(contentType, sent.finalUri.path);
    final format = _formatLabel(contentType, sent.finalUri.path);
    return [
      DetectedMediaItem(
        url: sent.finalUri,
        kind: kind,
        title: resolvedName,
        format: format,
        sizeBytes: size,
      ),
    ];
  } on DownloadException {
    rethrow;
  } on SocketException catch (e) {
    throw NetworkException('Medya incelenemedi: ${e.message}');
  } on TimeoutException {
    throw const NetworkException('Medya incelemesi zaman aşımına uğradı');
  } finally {
    client.close(force: true);
  }
}

/// Deduplicates by normalized URL (keeping richer metadata) and sorts by
/// resolution descending, then video/stream -> audio -> image -> file.
List<DetectedMediaItem> dedupeAndSortMedia(Iterable<DetectedMediaItem> items) {
  final map = <String, DetectedMediaItem>{};
  for (final item in items) {
    final key = _dedupeKey(item);
    final existing = map[key];
    map[key] = existing == null ? item : existing.mergeWith(item);
  }
  return _sortMedia(map.values.toList());
}

String _dedupeKey(DetectedMediaItem item) {
  // DASH representations share the same manifest URL; keep distinct heights.
  if (item.kind == DetectedMediaKind.dash && item.height != null) {
    return '${_normalizeUrl(item.url)}#h=${item.height}';
  }
  return _normalizeUrl(item.url);
}

String _normalizeUrl(Uri uri) => uri.removeFragment().toString();

List<DetectedMediaItem> _sortMedia(List<DetectedMediaItem> list) {
  list.sort((a, b) {
    if (a.isDrmProtected != b.isDrmProtected) {
      return a.isDrmProtected ? 1 : -1;
    }
    final hCmp = (b.height ?? 0).compareTo(a.height ?? 0);
    if (hCmp != 0) return hCmp;
    final kCmp = b._kindRank.compareTo(a._kindRank);
    if (kCmp != 0) return kCmp;
    return (b.sizeBytes ?? 0).compareTo(a.sizeBytes ?? 0);
  });
  return list;
}

Future<String> _readBoundedUtf8(
  HttpClientResponse response, {
  required int maxBytes,
}) async {
  final builder = BytesBuilder(copy: false);
  await for (final chunk in response) {
    if (builder.length + chunk.length > maxBytes) {
      final remaining = maxBytes - builder.length;
      if (remaining > 0) builder.add(chunk.sublist(0, remaining));
      break;
    }
    builder.add(chunk);
  }
  return utf8.decode(builder.takeBytes(), allowMalformed: true);
}

DetectedMediaKind _kindFromMimeOrPath(String mime, String path) {
  if (mime.startsWith('video/')) return DetectedMediaKind.video;
  if (mime.startsWith('audio/')) return DetectedMediaKind.audio;
  if (mime.startsWith('image/')) return DetectedMediaKind.image;
  final ext = path.toLowerCase().split('.').last;
  if (const {'mp4', 'webm', 'mkv', 'mov', 'm4v', 'avi', '3gp'}.contains(ext)) {
    return DetectedMediaKind.video;
  }
  if (const {'mp3', 'm4a', 'aac', 'flac', 'wav', 'ogg', 'opus'}.contains(ext)) {
    return DetectedMediaKind.audio;
  }
  if (const {'jpg', 'jpeg', 'png', 'gif', 'webp', 'heic'}.contains(ext)) {
    return DetectedMediaKind.image;
  }
  return DetectedMediaKind.file;
}

String _formatLabel(String mime, String path) {
  if (mime.contains('/')) {
    final sub = mime.split('/').last.toUpperCase();
    if (sub == 'MPEG') return 'MP3';
    if (sub == 'QUICKTIME') return 'MOV';
    return sub;
  }
  final dot = path.lastIndexOf('.');
  if (dot >= 0 && dot < path.length - 1) {
    return sanitizeFileName(path.substring(dot + 1)).toUpperCase();
  }
  return 'DOSYA';
}

String? _nameFromDisposition(String? header) {
  if (header == null || header.isEmpty) return null;
  final utf8Match = RegExp(
    r"filename\*\s*=\s*UTF-8''([^;]+)",
    caseSensitive: false,
  ).firstMatch(header);
  if (utf8Match != null) {
    return sanitizeFileName(Uri.decodeComponent(utf8Match.group(1)!.trim()));
  }
  final basicMatch = RegExp(
    r'filename\s*=\s*"?([^";]+)"?',
    caseSensitive: false,
  ).firstMatch(header);
  if (basicMatch != null) {
    return sanitizeFileName(basicMatch.group(1)!.trim());
  }
  return null;
}

String _formatBytesCompact(int bytes) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var i = 0;
  while (value >= 1024 && i < units.length - 1) {
    value /= 1024;
    i++;
  }
  return i == 0 ? '$bytes B' : '${value.toStringAsFixed(1)} ${units[i]}';
}
