import 'package:dm_core/dm_core.dart';
import 'package:test/test.dart';

void main() {
  group('AdBlocker', () {
    test('blocks known third-party ad and tracker hosts', () {
      final page = Uri.parse('https://example.com/article');
      expect(
        AdBlocker.shouldBlock(
          Uri.parse('https://pagead2.googlesyndication.com/pagead/js/adsbygoogle.js'),
          pageUrl: page,
        ),
        isTrue,
      );
      expect(
        AdBlocker.shouldBlock(
          Uri.parse('https://securepubads.g.doubleclick.net/tag/js/gpt.js'),
          pageUrl: page,
        ),
        isTrue,
      );
      expect(
        AdBlocker.shouldBlock(
          Uri.parse('https://cdn.taboola.com/libtrc/loader.js'),
          pageUrl: page,
        ),
        isTrue,
      );
    });

    test('never blocks first-party assets or media on same host', () {
      final page = Uri.parse('https://media.example.com/watch');
      expect(
        AdBlocker.shouldBlock(
          Uri.parse('https://cdn.example.com/video/1080p.mp4'),
          pageUrl: page,
        ),
        isFalse,
      );
      expect(
        AdBlocker.shouldBlock(
          Uri.parse('https://media.example.com/ads/ad-banner.png'),
          pageUrl: page,
        ),
        isFalse,
      );
      expect(
        AdBlocker.shouldBlock(
          Uri.parse('https://static.media.example.com/player.js'),
          pageUrl: page,
        ),
        isFalse,
      );
    });

    test('never blocks Google search or non-http schemes', () {
      expect(
        AdBlocker.shouldBlock(
          Uri.parse('https://www.google.com/search?q=flutter'),
          pageUrl: Uri.parse('https://example.com'),
        ),
        isFalse,
      );
      expect(
        AdBlocker.shouldBlock(Uri.parse('about:blank')),
        isFalse,
      );
    });

    test('respects global toggle and per-site exceptions', () {
      final ad = Uri.parse('https://doubleclick.net/pixel.gif');
      final page = Uri.parse('https://www.news.example.com/story');
      expect(AdBlocker.shouldBlock(ad, pageUrl: page, enabled: false), isFalse);
      expect(
        AdBlocker.shouldBlock(
          ad,
          pageUrl: page,
          exceptions: {'news.example.com'},
        ),
        isFalse,
      );
      expect(
        AdBlocker.shouldBlock(
          ad,
          pageUrl: page,
          exceptions: {'other.example.com'},
        ),
        isTrue,
      );
    });

    test('normalizeAdblockHost cleans URLs and www prefix', () {
      expect(normalizeAdblockHost('https://WWW.Example.COM/path'), 'example.com');
      expect(normalizeAdblockHost('  www.site.org  '), 'site.org');
      expect(normalizeAdblockHost(''), '');
    });
  });
}
