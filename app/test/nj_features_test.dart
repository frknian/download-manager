import 'dart:io';

import 'package:dm_core/dm_core.dart';
import 'package:download_manager/main.dart';
import 'package:download_manager/src/browser/browser_page.dart';
import 'package:download_manager/src/browser/browser_store.dart';
import 'package:download_manager/src/settings.dart';
import 'package:download_manager/src/ui/logo.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('AppLogo renders NEJDownloader semantics with red brand',
      (tester) async {
    expect(BrandColors.primary, const Color(0xFFD92335));
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: AppLogo(size: 64))),
    );
    expect(
      find.bySemanticsLabel('NEJDownloader logosu'),
      findsOneWidget,
    );
  });

  test('pure white light theme and pure black dark theme colors', () {
    final light = buildLightTheme();
    final dark = buildDarkTheme();
    expect(light.scaffoldBackgroundColor, const Color(0xFFFFFFFF));
    expect(light.colorScheme.surface, const Color(0xFFFFFFFF));
    expect(dark.scaffoldBackgroundColor, const Color(0xFF000000));
    expect(dark.colorScheme.surface, const Color(0xFF000000));
  });

  test('legacy settings migration defaults to Google, system theme, adblock on', () {
    final legacy = AppSettings.fromJson(
      const {
        'downloadDirectory': '/tmp',
        'removedLegacyStoryKey': true,
      },
      defaultDirectory: '/tmp',
    );
    expect(legacy.themeMode, AppThemeMode.system);
    expect(legacy.searchEngine, SearchEngine.google);
    expect(legacy.adblockEnabled, isTrue);
    expect(legacy.adblockExceptions, isEmpty);
  });

  test('theme and adblock settings persist cleanly', () {
    final settings = AppSettings(
      downloadDirectory: '/tmp',
      captureToken: 'a' * 64,
      themeMode: AppThemeMode.dark,
      adblockEnabled: false,
      adblockExceptions: ['WWW.Example.com'],
    );
    final back = AppSettings.fromJson(
      settings.toJson(),
      defaultDirectory: '/tmp',
    );
    expect(back.themeMode, AppThemeMode.dark);
    expect(back.adblockEnabled, isFalse);
    expect(back.adblockExceptions, ['example.com']);
  });

  test('BrowserStore persists and restores non-incognito open tabs', () async {
    final temp = await Directory.systemTemp.createTemp('nej_tabs_');
    addTearDown(() => temp.delete(recursive: true));
    final file = File('${temp.path}/browser.json');

    final store = await BrowserStore.load(file);
    store.saveOpenTabs([
      'https://example.com/one',
      'https://example.com/two',
      'javascript:alert(1)',
    ]);
    await store.flush();

    final reloaded = await BrowserStore.load(file);
    expect(reloaded.openTabs, [
      'https://example.com/one',
      'https://example.com/two',
    ]);
  });

  test('looksAmbiguousDownloadUrl catches extensionless download patterns', () {
    expect(
      looksAmbiguousDownloadUrl(Uri.parse('https://example.com/download?id=5')),
      isTrue,
    );
    expect(
      looksAmbiguousDownloadUrl(Uri.parse('https://example.com/get.php?file=a')),
      isTrue,
    );
    expect(
      looksAmbiguousDownloadUrl(Uri.parse('https://example.com/export?fmt=pdf')),
      isTrue,
    );
    expect(
      looksAmbiguousDownloadUrl(Uri.parse('https://example.com/about')),
      isFalse,
    );
  });

  test('duplicate detection finds active/paused URL via DownloadQueue', () async {
    final temp = await Directory.systemTemp.createTemp('nej_dup_');
    addTearDown(() => temp.delete(recursive: true));
    final queue = DownloadQueue();
    addTearDown(queue.dispose);
    final url = Uri.parse('https://example.com/archive.zip');
    queue.add(DownloadRequest(url: url, directory: temp.path), paused: true);
    expect(queue.findByUrl(url), isNotNull);
    expect(queue.findByUrl(Uri.parse('https://example.com/other.zip')), isNull);
  });
}
