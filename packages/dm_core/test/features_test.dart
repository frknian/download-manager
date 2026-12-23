import 'dart:convert';
import 'dart:io';

import 'package:dm_core/dm_core.dart';
import 'package:test/test.dart';

void main() {
  group('Batch URL parser', () {
    test('extracts unique valid URLs and skips comments/invalid lines', () {
      final result = parseBatchUrls('''
# sample batch
https://example.com/a.zip
  http://example.com/b.iso  
https://example.com/a.zip
not-a-url
ftp://example.com/file.bin
magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567
''');
      expect(result.urls.length, 3);
      expect(result.duplicateCount, 1);
      expect(result.invalidCount, 2);
      expect(result.urls.first.toString(), 'https://example.com/a.zip');
      expect(result.urls.last.scheme, 'magnet');
    });
  });

  group('Category classification', () {
    test('classifies common file types and flags', () {
      expect(classifyDownloadCategory('movie.mp4'), DownloadCategory.video);
      expect(classifyDownloadCategory('song.flac'), DownloadCategory.audio);
      expect(classifyDownloadCategory('notes.pdf'), DownloadCategory.document);
      expect(classifyDownloadCategory('pack.7z'), DownloadCategory.archive);
      expect(classifyDownloadCategory('app.apk'), DownloadCategory.software);
      expect(classifyDownloadCategory('pic.webp'), DownloadCategory.image);
      expect(
        classifyDownloadCategory('ubuntu.iso', isTorrent: true),
        DownloadCategory.torrent,
      );
      expect(
        classifyDownloadCategory('clip', isMedia: true),
        DownloadCategory.video,
      );
      expect(classifyDownloadCategory('data.xyz'), DownloadCategory.other);
    });
  });

  group('Extensionless download detection', () {
    test('recognizes attachment disposition and binary MIME types', () {
      expect(
        isDownloadableResponse(
          contentType: 'text/html',
          contentDisposition: 'attachment; filename="report.pdf"',
        ),
        isTrue,
      );
      expect(
        isDownloadableResponse(contentType: 'application/octet-stream'),
        isTrue,
      );
      expect(isDownloadableResponse(contentType: 'application/pdf'), isTrue);
      expect(isDownloadableResponse(contentType: 'video/mp4'), isTrue);
      expect(isDownloadableResponse(contentType: 'text/html; charset=utf-8'),
          isFalse);
      expect(isDownloadableResponse(contentType: 'application/json'), isFalse);
      expect(isDownloadableResponse(contentType: null), isFalse);
    });

    test('probeUrl detects extensionless endpoint via headers', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((req) async {
        req.response.headers
          ..contentType = ContentType('application', 'octet-stream')
          ..set('content-disposition', 'attachment; filename="bundle.bin"')
          ..set(HttpHeaders.acceptRangesHeader, 'bytes');
        req.response.contentLength = 1024;
        if (req.method == 'GET') {
          req.response.add(List<int>.filled(1024, 7));
        }
        await req.response.close();
      });

      final url = Uri.parse('http://127.0.0.1:${server.port}/download?id=42');
      final probe = await probeUrl(url);
      expect(probe.isDownloadable, isTrue);
      expect(probe.fileName, 'bundle.bin');
      expect(probe.size, 1024);
      expect(probe.supportsSegments, isTrue);
    });
  });

  group('Disk space & duplicate queue detection', () {
    test('availableDiskBytes returns a positive value on POSIX', () async {
      final free = await availableDiskBytes(Directory.systemTemp.path);
      if (Platform.isMacOS || Platform.isLinux) {
        expect(free, isNotNull);
        expect(free!, greaterThan(0));
      }
    });

    test('queue findByUrl detects non-canceled duplicates', () async {
      final temp = await Directory.systemTemp.createTemp('dm_dup_');
      addTearDown(() => temp.delete(recursive: true));
      final queue = DownloadQueue();
      addTearDown(queue.dispose);
      final url = Uri.parse('https://example.com/dup.zip');
      final task = queue.add(
        DownloadRequest(url: url, directory: temp.path),
        paused: true,
      );
      expect(queue.findByUrl(url), same(task));
      await queue.cancel(task);
      expect(queue.findByUrl(url), isNull);
    });
  });

  group('CaptureServer /status and Edge origin', () {
    test('returns queue status only for valid token and allowed origin',
        () async {
      const token = '0123456789abcdef0123456789abcdef';
      final server = CaptureServer(
        token: token,
        port: 0,
        onRequest: (_) {},
        onStatus: () => {
          'active': 1,
          'queued': 2,
          'completed': 3,
          'failed': 0,
          'totalSpeedBytes': 4096,
          'tasks': [
            {
              'id': 't1',
              'fileName': 'demo.zip',
              'state': 'downloading',
              'downloadedBytes': 512,
              'totalBytes': 1024,
              'bytesPerSecond': 4096.0,
              'etaSeconds': 1,
            }
          ],
        },
      );
      await server.start();
      addTearDown(server.stop);

      final client = HttpClient();
      addTearDown(() => client.close(force: true));

      Future<HttpClientResponse> get(String path,
          {String? origin, String? tok}) async {
        final req = await client.getUrl(
          Uri.parse('http://127.0.0.1:${server.boundPort}$path'),
        );
        if (origin != null) req.headers.set('Origin', origin);
        if (tok != null) req.headers.set(CaptureServer.tokenHeader, tok);
        return req.close();
      }

      // Evil website origin rejected
      final badOrigin = await get(
        '/status',
        origin: 'https://evil.example',
        tok: token,
      );
      await badOrigin.drain<void>();
      expect(badOrigin.statusCode, HttpStatus.forbidden);

      // Missing/bad token rejected
      final badToken = await get(
        '/status',
        origin: 'edge-extension://abcdef',
        tok: 'wrong-token-1234567890',
      );
      await badToken.drain<void>();
      expect(badToken.statusCode, HttpStatus.unauthorized);

      // Edge extension with valid token accepted
      final ok = await get(
        '/status',
        origin: 'edge-extension://abcdef',
        tok: token,
      );
      final body = jsonDecode(await utf8.decoder.bind(ok).join())
          as Map<String, dynamic>;
      expect(ok.statusCode, HttpStatus.ok);
      expect(body['active'], 1);
      expect(body['queued'], 2);
      expect((body['tasks'] as List).single['fileName'], 'demo.zip');
    });
  });
}
