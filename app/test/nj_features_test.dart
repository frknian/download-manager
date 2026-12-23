import 'dart:io';

import 'package:dm_core/dm_core.dart';
import 'package:download_manager/src/browser/browser_page.dart';
import 'package:download_manager/src/browser/browser_store.dart';
import 'package:download_manager/src/ui/logo.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('AppLogo renders NJ Downloader Manager semantics with red brand',
      (tester) async {
    expect(BrandColors.primary, const Color(0xFFD92335));
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: AppLogo(size: 64))),
    );
    expect(
      find.bySemanticsLabel('NJ Downloader Manager logosu'),
      findsOneWidget,
    );
  });

  test('BrowserStore persists and restores non-incognito open tabs', () async {
    final temp = await Directory.systemTemp.createTemp('nj_tabs_');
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
    final temp = await Directory.systemTemp.createTemp('nj_dup_');
    addTearDown(() => temp.delete(recursive: true));
    final queue = DownloadQueue();
    addTearDown(queue.dispose);
    final url = Uri.parse('https://example.com/archive.zip');
    queue.add(DownloadRequest(url: url, directory: temp.path), paused: true);
    expect(queue.findByUrl(url), isNotNull);
    expect(queue.findByUrl(Uri.parse('https://example.com/other.zip')), isNull);
  });
}
