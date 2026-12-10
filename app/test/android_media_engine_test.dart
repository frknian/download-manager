import 'dart:async';

import 'package:dm_core/dm_core.dart';
import 'package:download_manager/src/android_media_engine.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dm/ytdlp');
  const lines = EventChannel('dm/ytdlp/lines');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late MockStreamHandlerEventSink sink;
  final calls = <MethodCall>[];
  Map<String, Object?> Function(MethodCall call) reply = (_) => {};

  setUp(() {
    calls.clear();
    messenger.setMockStreamHandler(
      lines,
      MockStreamHandler.inline(onListen: (_, events) => sink = events),
    );
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return reply(call);
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    messenger.setMockStreamHandler(lines, null);
  });

  test(
    'adres ayrı gönderilir, kaçan son satırlar tam çıktıdan tamamlanır',
    () async {
      final engine = AndroidMediaEngine();
      await Future<void>.delayed(Duration.zero);
      reply = (call) {
        final id = (call.arguments as Map)['id'];
        sink.success({'id': id, 'line': 'DMTITLE Klip'});
        sink.success({'id': 'baska', 'line': 'yabancı'});
        return {
          'exitCode': 0,
          'stdout': 'DMTITLE Klip\nDMFILE /x/Klip.mp4\n',
          'stderr': '',
        };
      };

      final process = await engine.start('yt-dlp', [
        '--no-config',
        '-f',
        'b',
        '--',
        'https://vm.tiktok.com/ZMabc/',
      ]);
      final received = await process.lines.toList();
      final done = await process.done;

      final args = calls.single.arguments as Map;
      expect(args['url'], 'https://vm.tiktok.com/ZMabc/');
      expect(args['args'], ['--no-config', '-f', 'b']);
      expect(received, ['DMTITLE Klip', 'DMFILE /x/Klip.mp4']);
      expect(done.exitCode, 0);
    },
  );

  test('başlatılamayan kütüphane açık hata verir', () async {
    final engine = AndroidMediaEngine();
    reply = (_) => {'exitCode': 127, 'stdout': '', 'stderr': 'arşiv açılamadı'};
    expect(
      engine.run('yt-dlp', [
        '-J',
        '--',
        'https://x.com/a/status/1',
      ], timeout: const Duration(seconds: 5)),
      throwsA(isA<MediaToolMissingException>()),
    );
  });

  test('eski yt-dlp güncellenirken sorgu güncellemeyi bekler', () async {
    final engine = AndroidMediaEngine();
    final update = Completer<bool>();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'lastUpdate') return 0;
      if (call.method == 'update') return update.future;
      return {'exitCode': 0, 'stdout': '{}', 'stderr': ''};
    });
    final updating = engine.updateIfStale();
    await Future<void>.delayed(Duration.zero);
    final probe = engine.run('yt-dlp', [
      '-J',
      '--',
      'https://x.com/a/status/1',
    ], timeout: const Duration(seconds: 5));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(calls.map((c) => c.method), ['lastUpdate', 'update']);
    update.complete(true);
    await updating;
    await probe;
    expect(calls.map((c) => c.method), ['lastUpdate', 'update', 'run']);
  });

  test('adres sonda değilse reddedilir', () {
    expect(
      () => AndroidMediaEngine.splitArgs(['-J', 'https://x.com']),
      throwsArgumentError,
    );
  });
}
