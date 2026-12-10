import 'dart:async';
import 'dart:convert';

import 'package:dm_core/dm_core.dart';
import 'package:flutter/services.dart';

/// Android'de yt-dlp'yi uygulamaya gömülü youtubedl-android kütüphanesiyle çalıştırır.
class AndroidMediaEngine extends MediaEngine {
  AndroidMediaEngine() {
    // Tek abonelik: her indirme kendi kimliğine gelen satırları alır.
    const EventChannel('dm/ytdlp/lines')
        .receiveBroadcastStream()
        .listen((event) {
          if (event is! Map) return;
          final run = _running[event['id']];
          final line = event['line'];
          if (run != null && line is String) run.add(line);
        });
  }

  final MethodChannel _channel = const MethodChannel('dm/ytdlp');
  final Map<String, _AndroidMediaProcess> _running = {};
  int _counter = 0;

  /// Süren güncelleme. İlk açılışta gömülü yt-dlp eski olabilir; güncelleme sürerken
  /// başlayan sorgu eski sürümle çalışıp başarısız oluyordu.
  Future<void>? _updating;

  /// Kendiliğinden güncelleme aralığı; siteler değiştikçe eski yt-dlp çalışmaz olur.
  static const Duration autoUpdateInterval = Duration(days: 3);

  @override
  bool get isAvailable => true;

  @override
  bool get bundled => true;

  /// yt-dlp argümanları `--` ve adresle biter; kütüphane adresi ayrı ister.
  static (List<String>, String) splitArgs(List<String> args) {
    if (args.length < 2 || args[args.length - 2] != '--') {
      throw ArgumentError('yt-dlp argümanları "-- <adres>" ile bitmeli');
    }
    return (args.sublist(0, args.length - 2), args.last);
  }

  @override
  Future<MediaProcess> start(String ytDlp, List<String> args) async {
    final (options, url) = splitArgs(args);
    final id = 'dm-${DateTime.now().microsecondsSinceEpoch}-${_counter++}';
    final process = _AndroidMediaProcess(id, _channel);
    _running[id] = process;
    process.finish(
      _invoke('start', {'id': id, 'args': options, 'url': url}),
      onDone: () => _running.remove(id),
    );
    return process;
  }

  @override
  Future<MediaRunResult> run(
    String ytDlp,
    List<String> args, {
    required Duration timeout,
  }) async {
    final (options, url) = splitArgs(args);
    try {
      return await _invoke('run', {
        'args': options,
        'url': url,
      }).timeout(timeout);
    } on TimeoutException {
      throw const MediaDownloadException('Video bilgisi zamanında alınamadı');
    }
  }

  Future<MediaRunResult> _invoke(
    String method,
    Map<String, Object?> args,
  ) async {
    final pending = _updating;
    if (pending != null) {
      await pending.timeout(const Duration(seconds: 60), onTimeout: () {});
    }
    final Map<Object?, Object?>? result;
    try {
      result = await _channel.invokeMapMethod<Object?, Object?>(method, args);
    } on PlatformException catch (e) {
      throw MediaToolMissingException('yt-dlp çalıştırılamadı: ${e.message}');
    }
    final exitCode = result?['exitCode'];
    final stderr = result?['stderr'];
    if (exitCode == 127) {
      throw MediaToolMissingException(
        stderr is String ? stderr : 'yt-dlp başlatılamadı',
      );
    }
    return MediaRunResult(
      exitCode: exitCode is int ? exitCode : 1,
      stdout: result?['stdout'] as String? ?? '',
      stderr: stderr is String ? stderr : '',
    );
  }

  @override
  Future<String?> version(String ytDlp) async {
    try {
      return await _channel.invokeMethod<String>('version');
    } on PlatformException {
      return null;
    }
  }

  /// yt-dlp'nin son sürümünü GitHub'dan indirir; yeni sürüm geldiyse true.
  Future<bool> update() async {
    try {
      return await _channel.invokeMethod<bool>('update') ?? false;
    } on PlatformException catch (e) {
      throw MediaDownloadException('yt-dlp güncellenemedi: ${e.message}');
    }
  }

  /// Son güncellemenin üzerinden [autoUpdateInterval] geçtiyse günceller. Hata olursa
  /// gömülü sürüm kullanılmaya devam eder; bir sonraki açılışta yeniden denenir.
  Future<void> updateIfStale() async {
    try {
      final last = await _channel.invokeMethod<int>('lastUpdate') ?? 0;
      final age = DateTime.now().difference(
        DateTime.fromMillisecondsSinceEpoch(last),
      );
      if (age < autoUpdateInterval) return;
      final run = update().then<void>((_) {}, onError: (Object _) {});
      _updating = run;
      await run;
      _updating = null;
    } on Exception {
      return;
    }
  }
}

class _AndroidMediaProcess implements MediaProcess {
  _AndroidMediaProcess(this._id, this._channel);

  final String _id;
  final MethodChannel _channel;
  final _lines = StreamController<String>();
  final _done = Completer<MediaRunResult>();
  int _received = 0;

  void add(String line) {
    if (_lines.isClosed) return;
    _received++;
    _lines.add(line);
  }

  void finish(
    Future<MediaRunResult> result, {
    required void Function() onDone,
  }) {
    result
        .then(
          (value) {
            // Satırlar ayrı kanaldan gelir; sonuçtan önce ulaşmayanlar tam çıktıdan tamamlanır.
            // Dosya yolu son satırlardadır, kaybolursa indirme başarısız sayılırdı.
            final all = const LineSplitter().convert(value.stdout);
            for (final line in all.skip(_received)) {
              _lines.add(line);
            }
            _close(
              MediaRunResult(exitCode: value.exitCode, stderr: value.stderr),
            );
          },
          onError: (Object error) {
            _lines.addError(error);
            _close(MediaRunResult(exitCode: 1, stderr: '$error'));
          },
        )
        .whenComplete(onDone);
  }

  void _close(MediaRunResult result) {
    unawaited(_lines.close());
    if (!_done.isCompleted) _done.complete(result);
  }

  @override
  Stream<String> get lines => _lines.stream;

  @override
  Future<MediaRunResult> get done => _done.future;

  @override
  Future<void> stop() async {
    try {
      await _channel.invokeMethod<bool>('stop', {'id': _id});
    } on PlatformException {
      // Süreç zaten bitmiş olabilir.
    }
    await done;
  }
}
