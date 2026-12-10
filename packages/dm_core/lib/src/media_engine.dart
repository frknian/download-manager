import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'exceptions.dart';

/// yt-dlp'nin bir çalıştırmasının sonucu.
class MediaRunResult {
  const MediaRunResult({
    required this.exitCode,
    this.stdout = '',
    this.stderr = '',
  });

  final int exitCode;
  final String stdout;
  final String stderr;
}

/// Çalışan bir yt-dlp indirmesi.
abstract class MediaProcess {
  /// Standart çıktının satırları.
  Stream<String> get lines;

  /// Süreç bitince; [MediaRunResult.stdout] boştur, satırlar [lines] ile gelir.
  Future<MediaRunResult> get done;

  /// Süreci ve alt süreçlerini (ffmpeg) durdurur.
  Future<void> stop();
}

/// yt-dlp'yi çalıştıran katman. Masaüstünde araç ayrı süreç olarak başlatılır; Android'de
/// süreç başlatılamadığı için uygulama, kütüphaneye gömülü yt-dlp'yi çalıştıran kendi
/// motorunu [mediaEngine] değişkenine atar.
abstract class MediaEngine {
  const MediaEngine();

  /// Bu platformda video indirilebilir mi?
  bool get isAvailable;

  /// Araçlar uygulamayla birlikte geliyorsa true: yol aranmaz, ffmpeg'i motor bulur.
  bool get bundled => false;

  /// Argümanlar `--` ve adresle biter.
  Future<MediaProcess> start(String ytDlp, List<String> args);

  Future<MediaRunResult> run(
    String ytDlp,
    List<String> args, {
    required Duration timeout,
  });

  /// Sürüm; çalıştırılamazsa null.
  Future<String?> version(String ytDlp);
}

/// Etkin motor; varsayılanı masaüstü süreçleridir.
MediaEngine mediaEngine = const ProcessMediaEngine();

/// Windows'ta çıktı kodlaması Türkçe karakterleri bozmasın.
const Map<String, String> mediaProcessEnvironment = {
  'PYTHONIOENCODING': 'utf-8',
  'PYTHONUTF8': '1',
};

/// Masaüstü: yt-dlp ayrı süreç olarak çalışır.
class ProcessMediaEngine extends MediaEngine {
  const ProcessMediaEngine();

  @override
  bool get isAvailable =>
      Platform.isMacOS || Platform.isWindows || Platform.isLinux;

  @override
  Future<MediaProcess> start(String ytDlp, List<String> args) async {
    try {
      return _ProcessMediaProcess(
        await Process.start(ytDlp, args, environment: mediaProcessEnvironment),
      );
    } on ProcessException catch (e) {
      throw MediaToolMissingException('yt-dlp çalıştırılamadı: ${e.message}');
    }
  }

  @override
  Future<MediaRunResult> run(
    String ytDlp,
    List<String> args, {
    required Duration timeout,
  }) async {
    final ProcessResult result;
    try {
      result = await Process.run(
        ytDlp,
        args,
        environment: mediaProcessEnvironment,
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      ).timeout(timeout);
    } on ProcessException catch (e) {
      throw MediaToolMissingException('yt-dlp çalıştırılamadı: ${e.message}');
    } on TimeoutException {
      throw const MediaDownloadException('Video bilgisi zamanında alınamadı');
    }
    return MediaRunResult(
      exitCode: result.exitCode,
      stdout: result.stdout as String,
      stderr: result.stderr as String,
    );
  }

  @override
  Future<String?> version(String ytDlp) async {
    try {
      final result = await Process.run(ytDlp, ['--version']);
      if (result.exitCode != 0) return null;
      return (result.stdout as String).trim();
    } on ProcessException {
      return null;
    }
  }
}

class _ProcessMediaProcess implements MediaProcess {
  _ProcessMediaProcess(this._process) {
    final stderrDone = _process.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .forEach(_stderr.write);
    _done = Future.wait([_process.exitCode, stderrDone]).then(
      (values) => MediaRunResult(
        exitCode: values.first as int,
        stderr: _stderr.toString(),
      ),
    );
  }

  final Process _process;
  final _stderr = StringBuffer();
  late final Future<MediaRunResult> _done;

  @override
  late final Stream<String> lines = _process.stdout
      .transform(const Utf8Decoder(allowMalformed: true))
      .transform(const LineSplitter());

  @override
  Future<MediaRunResult> get done => _done;

  @override
  Future<void> stop() async {
    if (Platform.isWindows) {
      // Windows'ta kill alt süreçleri öldürmez; ffmpeg dosyayı kilitli tutardı.
      await Process.run('taskkill', ['/PID', '${_process.pid}', '/T', '/F']);
    } else {
      _process.kill(ProcessSignal.sigint);
    }
    await _process.exitCode.timeout(
      const Duration(seconds: 5),
      onTimeout: () {
        _process.kill(ProcessSignal.sigkill);
        return -1;
      },
    );
  }
}
