import 'dart:io';

import 'package:dm_core/dm_core.dart';
import 'package:download_manager/src/app_controller.dart';
import 'package:download_manager/src/browser/browser_store.dart';
import 'package:download_manager/src/browser/page_script.dart';
import 'package:download_manager/src/platform_bridge.dart';
import 'package:download_manager/src/settings.dart';
import 'package:download_manager/src/ui/download_sheet.dart';
import 'package:download_manager/src/ui/home_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _BrowserController extends AppController {
  _BrowserController({
    required super.settings,
    required super.queue,
    required super.bridge,
    required super.settingsFile,
  });

  MediaInfo videoInfo = const MediaInfo(title: 'Video', entries: []);
  final List<({Uri url, MediaOptions? media, bool paused, Uri? page})> calls =
      [];

  @override
  Future<MediaInfo> probeVideo(Uri url, {String? cookiesFile}) async =>
      videoInfo;

  @override
  Future<DownloadTask> addFromBrowser(
    Uri url, {
    Uri? page,
    MediaOptions? media,
    String? fileName,
    String? userAgent,
    bool paused = false,
  }) async {
    calls.add((url: url, media: media, paused: paused, page: page));
    return DownloadTask(
      DownloadRequest(url: url, directory: settings.downloadDirectory),
    );
  }
}

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('dm_mobile_test'));
  tearDown(() => dir.deleteSync(recursive: true));

  group('BrowserStore', () {
    test('ziyaretler kaydedilir, art arda aynı adres tek kayıttır', () async {
      final store = BrowserStore(File('${dir.path}/browser.json'));
      store
        ..recordVisit('https://a.com/', 'A')
        ..recordVisit('https://a.com/', '')
        ..recordVisit('https://b.com/', 'B')
        ..recordVisit('about:blank', 'boş');
      expect(store.history.map((e) => e.url), [
        'https://b.com/',
        'https://a.com/',
      ]);
      expect(store.history.last.title, 'A');

      expect(store.toggleBookmark('https://b.com/', 'B'), isTrue);
      expect(store.isBookmarked('https://b.com/'), isTrue);
      await store.flush();

      final loaded = await BrowserStore.load(File('${dir.path}/browser.json'));
      expect(loaded.history, hasLength(2));
      expect(loaded.bookmarks.single.title, 'B');
      expect(loaded.toggleBookmark('https://b.com/', 'B'), isFalse);
      expect(loaded.bookmarks, isEmpty);
      await loaded.flush();
    });

    test('geçmiş belirli bir andan sonrası için temizlenir', () async {
      final store = BrowserStore(File('${dir.path}/browser.json'));
      final now = DateTime(2026, 1, 2, 12);
      store
        ..recordVisit('https://eski.com/', '', at: DateTime(2026, 1, 1))
        ..recordVisit('https://yeni.com/', '', at: now);
      store.clearHistory(since: DateTime(2026, 1, 2));
      expect(store.history.single.url, 'https://eski.com/');
      store.clearHistory();
      expect(store.history, isEmpty);
      await store.flush();
    });

    test('bozuk dosyada boş başlar', () async {
      final file = File('${dir.path}/browser.json')..writeAsStringSync('{');
      final store = await BrowserStore.load(file);
      expect(store.history, isEmpty);
    });
  });

  test('adres çubuğu adres ile aramayı ayırır', () {
    Uri search(String q) => SearchEngine.duckDuckGo.search(q);
    expect(
      resolveAddressInput('https://x.com/a', search).toString(),
      'https://x.com/a',
    );
    expect(
      resolveAddressInput('ornek.com/sayfa', search).toString(),
      'https://ornek.com/sayfa',
    );
    final query = resolveAddressInput('kedi videoları', search);
    expect(query.host, 'duckduckgo.com');
    expect(query.queryParameters['q'], 'kedi videoları');
  });

  test('dosya bağlantıları uzantıdan tanınır', () {
    expect(looksLikeFileUrl(Uri.parse('https://a.com/b/setup.EXE')), isTrue);
    expect(looksLikeFileUrl(Uri.parse('https://a.com/v.mp4?x=1')), isTrue);
    expect(looksLikeFileUrl(Uri.parse('https://a.com/sayfa.html')), isFalse);
    expect(looksLikeFileUrl(Uri.parse('https://a.com/v1.2/sayfa')), isFalse);
  });

  test('sayfa betiğinin video, ses, görsel ve reklam iletileri çözülür', () {
    final media = PageMessage.parse(
      '{"type":"media","items":['
      '{"url":"https://cdn/v.mp4","kind":"video","height":720,"title":"Clip"},'
      '{"url":"https://cdn/a.mp3","kind":"audio"},'
      '{"url":"https://cdn/p.jpg","kind":"image","width":800,"height":600},'
      '{"url":"blob:https://x/1","kind":"video"}]}',
    );
    expect(media, isA<PageMediaFound>());
    final items = (media! as PageMediaFound).items;
    expect(items, hasLength(3));
    expect(items[0].kind, DetectedMediaKind.video);
    expect(items[0].height, 720);
    expect(items[1].isAudio, isTrue);
    expect(items[2].kind, DetectedMediaKind.image);

    final ad = PageMessage.parse('{"type":"adblocked","count":4}');
    expect(ad, isA<PageAdBlocked>());
    expect((ad! as PageAdBlocked).count, 4);

    final hold = PageMessage.parse(
      '{"type":"hold","href":"https://a.com/f.zip","text":" Dosya "}',
    );
    expect(hold, isA<PageLongPress>());
    expect((hold! as PageLongPress).text, 'Dosya');

    expect(PageMessage.parse('bozuk'), isNull);
    expect(PageMessage.parse('{"type":"hold","href":"javascript:x"}'), isNull);
  });

  test('indirme süzgeçleri durumlara göre ayırır', () {
    final task = DownloadTask(
      DownloadRequest(url: Uri.parse('https://a/b'), directory: dir.path),
    );
    expect(DownloadFilter.all.matches(task), isTrue);
    expect(DownloadFilter.active.matches(task), isTrue);
    expect(DownloadFilter.completed.matches(task), isFalse);
  });

  test('yeni ayarlar kaydedilip okunur', () {
    final settings =
        AppSettings(downloadDirectory: dir.path, captureToken: 'a' * 64)
          ..searchEngine = SearchEngine.google
          ..saveHistory = false
          ..askBeforeDownload = false
          ..clipboardSuggest = false;
    final back = AppSettings.fromJson(
      settings.toJson(),
      defaultDirectory: dir.path,
    );
    expect(back.searchEngine, SearchEngine.google);
    expect(back.saveHistory, isFalse);
    expect(back.askBeforeDownload, isFalse);
    expect(back.clipboardSuggest, isFalse);
    expect(back.blockThirdPartyCookies, isTrue);
    expect(back.useBrowserCookies, isTrue);
  });

  test('dosya türleri oynatıcı için tanınır', () {
    expect(AppController.mimeTypeOf('a.MP4'), 'video/mp4');
    expect(AppController.mimeTypeOf('a.mp3'), 'audio/mpeg');
    expect(AppController.mimeTypeOf('a.xyz'), isNull);
  });

  testWidgets('indirme sayfası kalite seçtirir, listeye ekler ve kaydeder', (
    tester,
  ) async {
    final controller =
        _BrowserController(
            settings: AppSettings(
              downloadDirectory: dir.path,
              captureToken: 'a' * 64,
              captureEnabled: false,
            ),
            queue: DownloadQueue(),
            bridge: PlatformBridge(),
            settingsFile: File('${dir.path}/settings.json'),
          )
          ..videoInfo = const MediaInfo(
            title: 'Konser',
            entries: [],
            qualities: [MediaQuality(height: 1080), MediaQuality(height: 480)],
          );
    final store = BrowserStore(File('${dir.path}/browser.json'));
    tester.view.physicalSize = const Size(600, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final page = Uri.parse('https://www.youtube.com/watch?v=abc');
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppController>.value(value: controller),
          ChangeNotifierProvider.value(value: store),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: DownloadSheet(url: page, page: page, asMedia: true),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Konser'), findsOneWidget);
    expect(find.text('480p'), findsOneWidget);
    expect(find.text('Yalnızca ses (MP3)'), findsOneWidget);

    await tester.tap(find.text('480p'));
    await tester.pump();
    await tester.tap(find.byTooltip('Kaydet'));
    await tester.pump();
    expect(store.isBookmarked(page.toString()), isTrue);

    await tester.tap(find.text('Listeye ekle'));
    await tester.pump();
    final call = controller.calls.single;
    expect(call.paused, isTrue);
    expect(call.media?.maxHeight, 480);
    expect(call.media?.format, MediaFormat.mp4);
    expect(call.page, page);
    // Kayıtlar bitmeden klasör silinirse Windows açık dosya yüzünden reddeder.
    final tmp = File('${controller.settingsFile.path}.tmp');
    for (var i = 0; i < 100; i++) {
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      if (controller.settingsFile.existsSync() && !tmp.existsSync()) break;
    }
    await tester.runAsync(store.flush);
  });
}
