import 'dart:io';

import 'package:dm_core/dm_core.dart';
import 'package:test/test.dart';

void main() {
  group('parseHlsManifest', () {
    test('extracts multi-resolution variants and detects separate audio', () {
      const playlist = '''
#EXTM3U
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="aud",NAME="Turkish",URI="audio.m3u8"
#EXT-X-STREAM-INF:BANDWIDTH=5000000,RESOLUTION=1920x1080,AUDIO="aud"
1080p/index.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=2500000,RESOLUTION=1280x720,AUDIO="aud"
720p/index.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=1000000,RESOLUTION=854x480,AUDIO="aud"
480p/index.m3u8
''';
      final items = parseHlsManifest(
        Uri.parse('https://cdn.example.com/v/master.m3u8'),
        playlist,
        title: 'Demo',
      );
      expect(items, hasLength(3));
      expect(items.map((e) => e.resolutionGroup).toList(), [
        '1080p',
        '720p',
        '480p',
      ]);
      expect(items.every((e) => e.hasSeparateAudio), isTrue);
      expect(items.every((e) => !e.isDrmProtected), isTrue);
      expect(items.first.url.toString(), 'https://cdn.example.com/v/1080p/index.m3u8');
    });

    test('safely rejects DRM-encrypted HLS streams', () {
      const drmPlaylist = '''
#EXTM3U
#EXT-X-KEY:METHOD=SAMPLE-AES,URI="skd://fairplay.example.com",KEYFORMAT="com.apple.streamingkeydelivery"
#EXTINF:6.0,
seg1.ts
''';
      final items = parseHlsManifest(
        Uri.parse('https://cdn.example.com/drm/master.m3u8'),
        drmPlaylist,
      );
      expect(items, hasLength(1));
      expect(items.single.isDrmProtected, isTrue);
      expect(items.single.resolutionGroup, 'DRM Korumalı');
    });
  });

  group('parseDashManifest', () {
    test('extracts video qualities, audio-only track, and estimated size', () {
      const mpd = '''
<MPD mediaPresentationDuration="PT1M40S">
  <Period>
    <AdaptationSet contentType="video" mimeType="video/mp4">
      <Representation id="1" width="1920" height="1080" bandwidth="4000000" mimeType="video/mp4"/>
      <Representation id="2" width="1280" height="720" bandwidth="2000000" mimeType="video/mp4"/>
    </AdaptationSet>
    <AdaptationSet contentType="audio" mimeType="audio/mp4">
      <Representation id="3" bandwidth="128000" mimeType="audio/mp4"/>
    </AdaptationSet>
  </Period>
</MPD>
''';
      final items = parseDashManifest(
        Uri.parse('https://cdn.example.com/manifest.mpd'),
        mpd,
      );
      expect(items.map((e) => e.resolutionGroup).toList(), [
        '1080p',
        '720p',
        'Ses',
      ]);
      expect(items.first.isSizeEstimated, isTrue);
      expect(items.first.sizeLabel, contains('Tahmin'));
      expect(items.first.hasSeparateAudio, isTrue);
    });

    test('safely rejects DASH manifest with ContentProtection', () {
      const drmMpd = '''
<MPD><Period><AdaptationSet>
  <ContentProtection schemeIdUri="urn:uuid:edef8ba9-79d6-4ace-a3c8-27dcd51d21ed"/>
</AdaptationSet></Period></MPD>
''';
      final items = parseDashManifest(
        Uri.parse('https://cdn.example.com/drm.mpd'),
        drmMpd,
      );
      expect(items.single.isDrmProtected, isTrue);
    });
  });

  test('dedupeAndSortMedia merges duplicates and prefers exact metadata', () {
    final url = Uri.parse('https://cdn.example.com/clip.mp4');
    final list = dedupeAndSortMedia([
      DetectedMediaItem(
        url: url,
        kind: DetectedMediaKind.video,
        sizeBytes: 500000,
        isSizeEstimated: true,
      ),
      DetectedMediaItem(
        url: Uri.parse('https://cdn.example.com/clip.mp4#t=1'),
        kind: DetectedMediaKind.video,
        height: 720,
        format: 'MP4',
        sizeBytes: 1048576,
        isSizeEstimated: false,
      ),
      DetectedMediaItem(
        url: Uri.parse('https://cdn.example.com/cover.jpg'),
        kind: DetectedMediaKind.image,
      ),
      DetectedMediaItem(
        url: Uri.parse('https://cdn.example.com/song.mp3'),
        kind: DetectedMediaKind.audio,
      ),
    ]);
    expect(list, hasLength(3));
    expect(list.first.height, 720);
    expect(list.first.isSizeEstimated, isFalse);
    expect(list.first.sizeLabel, '1.0 MB');
    expect(list[1].kind, DetectedMediaKind.audio);
    expect(list[2].kind, DetectedMediaKind.image);
    expect(list[2].sizeLabel, 'Boyut bilinmiyor');
  });

  test('inspectMediaCandidate probes local synthetic HTTP fixtures', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((req) async {
      switch (req.uri.path) {
        case '/master.m3u8':
          req.response.headers.contentType =
              ContentType('application', 'vnd.apple.mpegurl');
          req.response.write(
            '#EXTM3U\n'
            '#EXT-X-STREAM-INF:BANDWIDTH=3000000,RESOLUTION=1280x720\n'
            '720p.m3u8\n',
          );
        case '/video.bin':
          req.response.headers.contentType = ContentType('video', 'mp4');
          req.response.headers.set(
            'content-disposition',
            'attachment; filename="sample.mp4"',
          );
          req.response.contentLength = 2048;
      }
      await req.response.close();
    });

    final base = Uri.parse('http://127.0.0.1:${server.port}');
    final hls = await inspectMediaCandidate(base.resolve('/master.m3u8'));
    expect(hls.single.height, 720);
    expect(hls.single.kind, DetectedMediaKind.hls);

    final mp4 = await inspectMediaCandidate(base.resolve('/video.bin'));
    expect(mp4.single.kind, DetectedMediaKind.video);
    expect(mp4.single.title, 'sample.mp4');
    expect(mp4.single.sizeBytes, 2048);
  });
}
