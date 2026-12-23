import 'dart:io';

import 'package:dm_core/dm_core.dart';
import 'package:dm_core/src/media.dart' show buildMediaDownloadArgs;
import 'package:test/test.dart';

/// Defensive white-box regression tests executed strictly on local loopback
/// fixtures and synthetic inputs (no external systems touched).
void main() {
  group('Cross-origin redirect credential shedding', () {
    test('isSameOrigin checks scheme, host, and effective port', () {
      expect(
        isSameOrigin(
          Uri.parse('https://a.example:443/1'),
          Uri.parse('https://a.example/2'),
        ),
        isTrue,
      );
      expect(
        isSameOrigin(
          Uri.parse('http://a.example:80/1'),
          Uri.parse('http://a.example/2'),
        ),
        isTrue,
      );
      expect(
        isSameOrigin(
          Uri.parse('https://a.example/1'),
          Uri.parse('http://a.example/1'),
        ),
        isFalse,
      );
      final downgraded = withoutCredentialHeaders(const {
        'Authorization': 'Bearer tok',
        'Cookie': 'sid=1',
        'Proxy-Authorization': 'Basic abc',
        'Accept': '*/*',
      });
      expect(downgraded, {'Accept': '*/*'});
      expect(
        isSameOrigin(
          Uri.parse('http://127.0.0.1:8001/1'),
          Uri.parse('http://127.0.0.1:8002/1'),
        ),
        isFalse,
      );
    });

    test('strips Authorization, Cookie, and Proxy-Authorization on cross-origin 302',
        () async {
      final target = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final origin = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() async {
        await target.close(force: true);
        await origin.close(force: true);
      });

      Map<String, List<String>>? receivedHeaders;
      target.listen((req) async {
        receivedHeaders = {};
        req.headers.forEach((k, v) => receivedHeaders![k.toLowerCase()] = v);
        req.response.statusCode = HttpStatus.ok;
        req.response.write('ok');
        await req.response.close();
      });

      origin.listen((req) async {
        req.response.statusCode = HttpStatus.found;
        req.response.headers.set(
          HttpHeaders.locationHeader,
          'http://127.0.0.1:${target.port}/final',
        );
        await req.response.close();
      });

      final client = HttpClient();
      addTearDown(() => client.close(force: true));
      final opened = await openUrlFollowingRedirects(
        client,
        'GET',
        Uri.parse('http://127.0.0.1:${origin.port}/start'),
        headers: const {
          'Authorization': 'Bearer synthetic-secret-token',
          'Cookie': 'session=synthetic-cookie',
          'Proxy-Authorization': 'Basic c3ludGhldGlj',
          'X-Safe-Header': 'keep-me',
        },
      );
      await opened.response.drain<void>();

      expect(receivedHeaders, isNotNull);
      expect(receivedHeaders!.containsKey('authorization'), isFalse);
      expect(receivedHeaders!.containsKey('cookie'), isFalse);
      expect(receivedHeaders!.containsKey('proxy-authorization'), isFalse);
      expect(receivedHeaders!['x-safe-header'], ['keep-me']);
    });

    test('rejects non-http(s) redirect target such as file://', () async {
      final origin = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => origin.close(force: true));
      origin.listen((req) async {
        req.response.statusCode = HttpStatus.found;
        req.response.headers.set(HttpHeaders.locationHeader, 'file:///etc/passwd');
        await req.response.close();
      });

      final client = HttpClient();
      addTearDown(() => client.close(force: true));
      await expectLater(
        openUrlFollowingRedirects(
          client,
          'GET',
          Uri.parse('http://127.0.0.1:${origin.port}/evil'),
        ),
        throwsA(isA<InvalidUrlException>()),
      );
    });
  });

  group('Sanitization and path traversal defenses', () {
    test('sanitizeFileName neutralizes traversal, nulls, and reserved names', () {
      expect(sanitizeFileName('../../etc/passwd'), 'passwd');
      expect(sanitizeFileName('..\\..\\windows\\system32\\cmd.exe'), 'cmd.exe');
      expect(sanitizeFileName('CON.txt'), '_CON.txt');
      expect(sanitizeFileName('bad\x00name.pdf'), 'bad_name.pdf');
      expect(sanitizeFileName('...'), 'download');
    });

    test('deleteTorrentFolder refuses paths outside downloads directory', () async {
      final root = await Directory.systemTemp.createTemp('dm_sec_root_');
      final outside = await Directory.systemTemp.createTemp('dm_sec_out_');
      addTearDown(() async {
        if (await root.exists()) await root.delete(recursive: true);
        if (await outside.exists()) await outside.delete(recursive: true);
      });

      await expectLater(
        deleteTorrentFolder(root.path, outside.path),
        throwsA(isA<DiskException>()),
      );
      expect(await outside.exists(), isTrue);
    });
  });

  group('CaptureServer negative security tests', () {
    test('blocks DNS rebinding Host, web Origin, bad token, and oversized body',
        () async {
      const token = 'abcdef0123456789abcdef0123456789';
      final server = CaptureServer(
        token: token,
        port: 0,
        onRequest: (_) => fail('malicious request must never reach onRequest'),
      );
      await server.start();
      addTearDown(server.stop);

      final client = HttpClient();
      addTearDown(() => client.close(force: true));

      // DNS rebinding Host header
      final badHost = await client.getUrl(
        Uri.parse('http://127.0.0.1:${server.boundPort}/ping'),
      );
      badHost.headers.set(HttpHeaders.hostHeader, 'attacker.example');
      badHost.headers.set(CaptureServer.tokenHeader, token);
      final badHostRes = await badHost.close();
      await badHostRes.drain<void>();
      expect(badHostRes.statusCode, HttpStatus.forbidden);

      // Web Origin header
      final badOrigin = await client.getUrl(
        Uri.parse('http://127.0.0.1:${server.boundPort}/ping'),
      );
      badOrigin.headers.set('Origin', 'https://attacker.example');
      badOrigin.headers.set(CaptureServer.tokenHeader, token);
      final badOriginRes = await badOrigin.close();
      await badOriginRes.drain<void>();
      expect(badOriginRes.statusCode, HttpStatus.forbidden);

      // Bad token
      final badToken = await client.getUrl(
        Uri.parse('http://127.0.0.1:${server.boundPort}/ping'),
      );
      badToken.headers.set(CaptureServer.tokenHeader, 'wrong' * 8);
      final badTokenRes = await badToken.close();
      await badTokenRes.drain<void>();
      expect(badTokenRes.statusCode, HttpStatus.unauthorized);

      // Oversized body
      final big = await client.postUrl(
        Uri.parse('http://127.0.0.1:${server.boundPort}/download'),
      );
      big.headers.contentType = ContentType.json;
      big.headers.set(CaptureServer.tokenHeader, token);
      big.add(List<int>.filled(70 * 1024, 0x41));
      final bigRes = await big.close();
      await bigRes.drain<void>();
      expect(bigRes.statusCode, HttpStatus.requestEntityTooLarge);
    });
  });

  group('Media subprocess argument injection defenses', () {
    test('buildMediaDownloadArgs isolates URL after -- and uses --no-config', () {
      final args = buildMediaDownloadArgs(
        url: Uri.parse('https://example.com/--exec=id'),
        options: const MediaOptions(),
        homeDir: '/tmp/home',
        tempDir: '/tmp/temp',
        ffmpeg: '/usr/bin/ffmpeg',
      );
      expect(args.contains('--no-config'), isTrue);
      final sep = args.indexOf('--');
      expect(sep, greaterThan(0));
      expect(sep, args.length - 2);
      expect(args.last, 'https://example.com/--exec=id');
    });
  });
}
