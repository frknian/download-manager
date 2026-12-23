import 'dart:async';

import 'package:dm_core/dm_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../app_controller.dart';
import '../ui/download_sheet.dart';
import 'browser_store.dart';
import 'history_page.dart';
import 'page_script.dart';

/// Masaüstü sitesi istendiğinde gönderilen tarayıcı kimliği.
const String desktopUserAgent =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

/// WebView önbelleğini siler; Android'de önbellek tüm WebView'lar için ortaktır.
Future<void> clearWebCache() => WebViewController().clearCache();

/// Uzantısız ama indirme olasılığı yüksek adresleri (ör. `download.php?id=1`,
/// `/export`, `?attachment=1`) belirler; ardından `HEAD` başlıklarıyla doğrulanır.
bool looksAmbiguousDownloadUrl(Uri uri) {
  final path = uri.path.toLowerCase();
  final query = uri.query.toLowerCase();
  if (path.contains('/download') ||
      path.contains('/export') ||
      path.contains('/attachment') ||
      path.endsWith('.php') ||
      path.endsWith('.ashx') ||
      path.endsWith('.aspx')) {
    return true;
  }
  return query.contains('download=') ||
      query.contains('attachment=') ||
      query.contains('export=download') ||
      query.contains('file=');
}

class _BrowserTab {
  _BrowserTab({
    required this.id,
    required this.controller,
    this.incognito = false,
    this.showHome = true,
    this.current,
  });

  final int id;
  final WebViewController controller;
  final bool incognito;
  bool showHome;
  bool desktopMode = false;
  Uri? current;
  String title = '';
  int progress = 100;
  bool canGoForward = false;
  List<PageMedia> pageMedia = const [];
}

/// Uygulama içi çok sekmeli tarayıcı (Android).
/// Sayfadaki videoları ve uzantılı/uzantısız dosya bağlantılarını yakalar,
/// birden fazla medya öğesini toplu seçtirir ve sekme geri yükleme sunar.
class BrowserPage extends StatefulWidget {
  const BrowserPage({super.key});

  @override
  State<BrowserPage> createState() => _BrowserPageState();
}

class _BrowserPageState extends State<BrowserPage> {
  final List<_BrowserTab> _tabs = [];
  int _nextTabId = 1;
  int _activeIndex = 0;

  final _address = TextEditingController();
  final _addressFocus = FocusNode();
  StreamSubscription<Uri>? _requests;

  AppController get _app => context.read<AppController>();
  _BrowserTab get _active => _tabs[_activeIndex];

  @override
  void initState() {
    super.initState();
    final saved = context.read<BrowserStore>().openTabs;
    if (saved.isEmpty) {
      _createTab(select: true);
    } else {
      for (final raw in saved) {
        final uri = Uri.tryParse(raw);
        if (uri != null) {
          _createTab(initialUrl: uri, select: false, persist: false);
        }
      }
      if (_tabs.isEmpty) _createTab(select: true);
      _syncAddressBar();
    }
    _requests = _app.browserRequests.listen(_load);
  }

  _BrowserTab _createTab({
    Uri? initialUrl,
    bool incognito = false,
    bool select = true,
    bool persist = true,
  }) {
    late final _BrowserTab tab;
    final web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel(
        pageChannelName,
        onMessageReceived: (message) => _onMessage(tab, message),
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (url) => _onUrl(tab, url, started: true),
          onUrlChange: (change) {
            if (change.url != null) _onUrl(tab, change.url!);
          },
          onProgress: (value) {
            if (mounted && identical(tab, _active)) {
              setState(() => tab.progress = value);
            } else {
              tab.progress = value;
            }
          },
          onPageFinished: (_) => unawaited(_onPageFinished(tab)),
          onNavigationRequest: (request) => _onNavigationRequest(tab, request),
        ),
      );
    _applyPrivacy(web);
    tab = _BrowserTab(
      id: _nextTabId++,
      controller: web,
      incognito: incognito,
      showHome: initialUrl == null,
      current: initialUrl,
    );
    _tabs.add(tab);
    if (select) _activeIndex = _tabs.length - 1;
    if (initialUrl != null) unawaited(web.loadRequest(initialUrl));
    if (persist) _persistTabs();
    return tab;
  }

  void _applyPrivacy(WebViewController web) {
    final platform = web.platform;
    if (platform is AndroidWebViewController) {
      final cookies = WebViewCookieManager().platform;
      if (cookies is AndroidWebViewCookieManager) {
        unawaited(
          cookies.setAcceptThirdPartyCookies(
            platform,
            !_app.settings.blockThirdPartyCookies,
          ),
        );
      }
      unawaited(platform.setMediaPlaybackRequiresUserGesture(true));
    }
  }

  @override
  void dispose() {
    unawaited(_requests?.cancel());
    if (_tabs.any((t) => t.incognito)) unawaited(_wipeSession());
    _address.dispose();
    _addressFocus.dispose();
    super.dispose();
  }

  void _persistTabs() {
    final urls = [
      for (final t in _tabs)
        if (!t.incognito && !t.showHome && t.current != null)
          t.current!.toString(),
    ];
    context.read<BrowserStore>().saveOpenTabs(urls);
  }

  void _syncAddressBar() {
    if (_addressFocus.hasFocus) return;
    _address.text = _active.showHome ? '' : (_active.current?.toString() ?? '');
  }

  void _onUrl(_BrowserTab tab, String url, {bool started = false}) {
    final uri = Uri.tryParse(url);
    if (uri == null || !mounted) return;
    tab.current = uri;
    if (started) tab.pageMedia = const [];
    if (identical(tab, _active)) {
      setState(() {
        if (!_addressFocus.hasFocus) _address.text = url;
      });
      unawaited(_updateNavState(tab));
    }
    _persistTabs();
  }

  Future<void> _onPageFinished(_BrowserTab tab) async {
    try {
      await tab.controller.runJavaScript(pageScript);
    } on PlatformException {
      // Bazı sayfalar (ör. hata sayfası) betiği kabul etmez.
    }
    final title = await tab.controller.getTitle() ?? '';
    if (!mounted) return;
    tab.title = title;
    final url = tab.current;
    if (url != null && !tab.incognito && _app.settings.saveHistory) {
      context.read<BrowserStore>().recordVisit(url.toString(), title);
    }
    if (identical(tab, _active)) {
      setState(() {});
      await _updateNavState(tab);
    }
  }

  Future<void> _updateNavState(_BrowserTab tab) async {
    final forward = await tab.controller.canGoForward();
    if (mounted) {
      tab.canGoForward = forward;
      if (identical(tab, _active)) setState(() {});
    }
  }

  NavigationDecision _onNavigationRequest(
    _BrowserTab tab,
    NavigationRequest request,
  ) {
    final uri = Uri.tryParse(request.url);
    if (uri == null) return NavigationDecision.prevent;
    if (!(uri.isScheme('http') ||
        uri.isScheme('https') ||
        uri.isScheme('about') ||
        uri.isScheme('data') ||
        uri.isScheme('blob'))) {
      _snack('Bu bağlantı tarayıcıda açılamıyor');
      return NavigationDecision.prevent;
    }
    if (request.isMainFrame &&
        (uri.isScheme('http') || uri.isScheme('https'))) {
      if (looksLikeFileUrl(uri)) {
        unawaited(_offerDownload(uri, tab: tab));
        return NavigationDecision.prevent;
      }
      if (looksAmbiguousDownloadUrl(uri)) {
        unawaited(_probeAndOfferIfDownloadable(uri, tab: tab));
      }
    }
    return NavigationDecision.navigate;
  }

  Future<void> _probeAndOfferIfDownloadable(
    Uri uri, {
    required _BrowserTab tab,
  }) async {
    try {
      final probe = await probeUrl(
        uri,
        timeout: const Duration(seconds: 6),
        proxy: _app.settings.proxy,
      );
      if (!mounted || !probe.isDownloadable) return;
      await _offerDownload(uri, tab: tab);
    } on DownloadException {
      // Başlık sorgusu başarısızsa normal sayfa yüklemesi sürer.
    }
  }

  void _onMessage(_BrowserTab tab, JavaScriptMessage message) {
    switch (PageMessage.parse(message.message)) {
      case PageMediaFound(:final items):
        tab.pageMedia = items;
        if (mounted && identical(tab, _active)) setState(() {});
      case final PageLongPress press:
        if (identical(tab, _active)) unawaited(_showLinkMenu(press));
      case null:
        break;
    }
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _offerDownload(
    Uri url, {
    _BrowserTab? tab,
    bool asMedia = false,
  }) async {
    final sourceTab = tab ?? _active;
    if (!_app.settings.askBeforeDownload && !asMedia) {
      try {
        await _app.addFromBrowser(
          url,
          page: sourceTab.current,
          userAgent: sourceTab.desktopMode ? desktopUserAgent : null,
        );
        _snack('İndirme başladı');
      } on DownloadException catch (e) {
        _snack(e.message);
      }
      return;
    }
    if (!mounted) return;
    await DownloadSheet.show(
      context,
      url: url,
      page: sourceTab.current,
      title: asMedia ? sourceTab.title : null,
      asMedia: asMedia,
      userAgent: sourceTab.desktopMode ? desktopUserAgent : null,
    );
  }

  void _load(Uri url) {
    final tab = _active;
    setState(() {
      tab.showHome = false;
      tab.current = url;
      tab.pageMedia = const [];
      _address.text = url.toString();
    });
    _addressFocus.unfocus();
    unawaited(tab.controller.loadRequest(url));
    _persistTabs();
  }

  void _submitAddress(String text) {
    if (text.trim().isEmpty) return;
    _load(resolveAddressInput(text, _app.settings.searchEngine.search));
  }

  Future<void> _goBack() async {
    final tab = _active;
    if (await tab.controller.canGoBack()) {
      await tab.controller.goBack();
    } else if (!tab.showHome) {
      setState(() => tab.showHome = true);
      _persistTabs();
    }
  }

  Future<void> _wipeSession() async {
    await _active.controller.clearCache();
    await _active.controller.clearLocalStorage();
    await _app.bridge.clearBrowserData(cookies: true, storage: true);
    await _app.deleteCookieFiles();
  }

  Future<void> _closeTab(int index) async {
    final closing = _tabs[index];
    final wasLastPrivate =
        closing.incognito &&
        _tabs.where((t) => t.incognito).length == 1;
    setState(() {
      _tabs.removeAt(index);
      if (_tabs.isEmpty) {
        _createTab(select: true, persist: false);
      } else if (_activeIndex >= _tabs.length) {
        _activeIndex = _tabs.length - 1;
      }
      _syncAddressBar();
    });
    if (wasLastPrivate) {
      await _wipeSession();
      _snack('Gizli sekme kapandı; paylaşılan WebView çerez ve önbelleği silindi');
    }
    _persistTabs();
  }

  Future<void> _openTabSwitcher() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Row(
                  children: [
                    Text(
                      'Sekmeler (${_tabs.length})',
                      style: Theme.of(sheetContext).textTheme.titleMedium,
                    ),
                    const Spacer(),
                    TextButton.icon(
                      icon: const Icon(Icons.add),
                      label: const Text('Yeni'),
                      onPressed: () {
                        Navigator.pop(sheetContext);
                        setState(() {
                          _createTab(select: true);
                          _syncAddressBar();
                        });
                      },
                    ),
                    TextButton.icon(
                      icon: const Icon(Icons.visibility_off_outlined),
                      label: const Text('Gizli'),
                      onPressed: () {
                        Navigator.pop(sheetContext);
                        setState(() {
                          _createTab(incognito: true, select: true);
                          _syncAddressBar();
                        });
                        _snack(
                          'Uyarı: Android WebView çerez havuzunu sekmeler '
                          'arasında paylaşır. Gizli sekme geçmişe yazılmaz ve '
                          'kapatınca çerezler temizlenir.',
                        );
                      },
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              for (var i = 0; i < _tabs.length; i++)
                ListTile(
                  selected: i == _activeIndex,
                  leading: Icon(
                    _tabs[i].incognito
                        ? Icons.visibility_off_outlined
                        : Icons.tab,
                  ),
                  title: Text(
                    _tabs[i].showHome
                        ? (_tabs[i].incognito
                              ? 'Gizli başlangıç'
                              : 'Başlangıç sayfası')
                        : (_tabs[i].title.isNotEmpty
                              ? _tabs[i].title
                              : _tabs[i].current.toString()),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: _tabs[i].showHome
                      ? null
                      : Text(
                          _tabs[i].current?.host ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    setState(() {
                      _activeIndex = i;
                      _syncAddressBar();
                    });
                  },
                  trailing: IconButton(
                    tooltip: 'Sekmeyi kapat',
                    icon: const Icon(Icons.close),
                    onPressed: () {
                      Navigator.pop(sheetContext);
                      unawaited(_closeTab(i));
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _toggleDesktop() async {
    final tab = _active;
    setState(() => tab.desktopMode = !tab.desktopMode);
    await tab.controller.setUserAgent(
      tab.desktopMode ? desktopUserAgent : null,
    );
    if (!tab.showHome) await tab.controller.reload();
  }

  Future<void> _openHistory({required bool bookmarks}) async {
    final url = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => HistoryPage(bookmarks: bookmarks)),
    );
    if (url != null) _load(Uri.parse(url));
  }

  Future<void> _showLinkMenu(PageLongPress press) async {
    if (!mounted) return;
    final link = press.link;
    final image = press.image;
    final tab = _active;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        void close() => Navigator.pop(sheetContext);
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              ListTile(
                title: Text(
                  press.text.isNotEmpty
                      ? press.text
                      : (link ?? image).toString(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  (link ?? image).toString(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const Divider(height: 1),
              if (link != null) ...[
                ListTile(
                  leading: const Icon(Icons.open_in_browser),
                  title: const Text('Aç'),
                  onTap: () {
                    close();
                    _load(link);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.tab),
                  title: const Text('Yeni sekmede aç'),
                  onTap: () {
                    close();
                    setState(() {
                      _createTab(initialUrl: link, select: true);
                      _syncAddressBar();
                    });
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.download),
                  title: const Text('Bağlantıyı indir'),
                  onTap: () {
                    close();
                    unawaited(
                      DownloadSheet.show(
                        context,
                        url: link,
                        page: tab.current,
                        title: press.text,
                        asMedia: isMediaSupported && isLikelyMediaUrl(link),
                      ),
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.playlist_add),
                  title: const Text('İndirme listesine ekle'),
                  onTap: () {
                    close();
                    unawaited(_addPaused(link));
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.share_outlined),
                  title: const Text('Bağlantıyı paylaş'),
                  onTap: () {
                    close();
                    unawaited(_app.bridge.shareText(link.toString()));
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.bookmark_add_outlined),
                  title: const Text('Bağlantıyı kaydet'),
                  onTap: () {
                    close();
                    final store = context.read<BrowserStore>();
                    if (!store.isBookmarked(link.toString())) {
                      store.toggleBookmark(link.toString(), press.text);
                    }
                    _snack('Kaydedilenlere eklendi');
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.copy),
                  title: const Text('Bağlantıyı kopyala'),
                  onTap: () {
                    close();
                    unawaited(
                      Clipboard.setData(ClipboardData(text: link.toString())),
                    );
                  },
                ),
              ],
              if (image != null)
                ListTile(
                  leading: const Icon(Icons.image_outlined),
                  title: const Text('Görseli indir'),
                  onTap: () {
                    close();
                    unawaited(
                      DownloadSheet.show(context, url: image, page: tab.current),
                    );
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _addPaused(Uri link) async {
    try {
      await _app.addFromBrowser(link, page: _active.current, paused: true);
      _snack('İndirme listesine eklendi');
    } on DownloadException catch (e) {
      _snack(e.message);
    }
  }

  /// İndir düğmesi: sayfanın videosu ve sayfada bulunan doğrudan medya dosyaları
  /// için çoklu seçim ve tek dokunuşla kuyruğa ekleme.
  Future<void> _showPageDownloads() async {
    final tab = _active;
    final page = tab.current;
    if (page == null || tab.showHome) return;
    final media = tab.pageMedia;
    if (media.isEmpty) {
      await _offerDownload(page, tab: tab, asMedia: isMediaSupported);
      return;
    }
    final selected = <int>{};
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isMediaSupported)
                ListTile(
                  leading: const Icon(Icons.smart_display_outlined),
                  title: const Text('Sayfadaki videoyu indir'),
                  subtitle: const Text('Kalite ve boyut önizlemesiyle'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    unawaited(_offerDownload(page, tab: tab, asMedia: true));
                  },
                ),
              if (media.length > 1)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Text(
                        '${media.length} medya öğesi bulundu',
                        style: Theme.of(sheetContext).textTheme.titleSmall,
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: () => setSheetState(() {
                          if (selected.length == media.length) {
                            selected.clear();
                          } else {
                            selected.addAll(
                              List.generate(media.length, (i) => i),
                            );
                          }
                        }),
                        child: Text(
                          selected.length == media.length
                              ? 'Temizle'
                              : 'Tümünü seç',
                        ),
                      ),
                    ],
                  ),
                ),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: media.length,
                  itemBuilder: (_, index) {
                    final item = media[index];
                    final name =
                        item.url.pathSegments.lastOrNull ?? item.url.host;
                    return CheckboxListTile(
                      value: selected.contains(index),
                      secondary: Icon(
                        item.isAudio ? Icons.audiotrack : Icons.movie_outlined,
                      ),
                      title: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(item.url.host),
                      onChanged: (checked) => setSheetState(() {
                        if (checked == true) {
                          selected.add(index);
                        } else {
                          selected.remove(index);
                        }
                      }),
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(sheetContext),
                      child: const Text('Kapat'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      icon: const Icon(Icons.download),
                      label: Text(
                        selected.isEmpty
                            ? 'İlkini seç'
                            : '${selected.length} öğeyi indir',
                      ),
                      onPressed: () {
                        final chosen = selected.isEmpty
                            ? [media.first]
                            : [for (final i in selected) media[i]];
                        Navigator.pop(sheetContext);
                        unawaited(_downloadSelectedMedia(chosen, tab));
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _downloadSelectedMedia(
    List<PageMedia> items,
    _BrowserTab tab,
  ) async {
    if (items.length == 1) {
      await _offerDownload(items.first.url, tab: tab);
      return;
    }
    var added = 0;
    for (final item in items) {
      try {
        await _app.addFromBrowser(
          item.url,
          page: tab.current,
          userAgent: tab.desktopMode ? desktopUserAgent : null,
        );
        added++;
      } on DownloadException {
        // Geçersiz öğeyi atla, diğerleri kuyruğa eklensin.
      }
    }
    _snack('$added medya öğesi kuyruğa eklendi');
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<BrowserStore>();
    final tab = _active;
    final current = tab.current;
    final bookmarked =
        current != null && store.isBookmarked(current.toString());
    final hasVideo =
        !tab.showHome &&
        current != null &&
        (tab.pageMedia.isNotEmpty || isLikelyMediaUrl(current));
    final theme = Theme.of(context);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_goBack());
      },
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: tab.incognito
              ? theme.colorScheme.inverseSurface
              : null,
          foregroundColor: tab.incognito
              ? theme.colorScheme.onInverseSurface
              : null,
          titleSpacing: 8,
          leading: tab.incognito
              ? const Icon(Icons.visibility_off_outlined)
              : null,
          automaticallyImplyLeading: false,
          title: TextField(
            controller: _address,
            focusNode: _addressFocus,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.go,
            autocorrect: false,
            style: theme.textTheme.bodyMedium,
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              hintText: tab.incognito
                  ? 'Gizli arama veya adres'
                  : 'Ara veya adres yazın',
              prefixIcon: Icon(
                current?.isScheme('https') == true
                    ? Icons.lock_outline
                    : Icons.search,
                size: 18,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 8),
            ),
            onTap: () => _address.selection = TextSelection(
              baseOffset: 0,
              extentOffset: _address.text.length,
            ),
            onSubmitted: _submitAddress,
          ),
          actions: [
            IconButton(
              tooltip: 'Sekmeler',
              icon: Badge(
                label: Text('${_tabs.length}'),
                child: const Icon(Icons.tab),
              ),
              onPressed: () => unawaited(_openTabSwitcher()),
            ),
            IconButton(
              tooltip: 'Yenile',
              icon: const Icon(Icons.refresh),
              onPressed: tab.showHome
                  ? null
                  : () => unawaited(tab.controller.reload()),
            ),
            PopupMenuButton<String>(
              onSelected: (value) => unawaited(_onMenu(value)),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'new_tab',
                  child: const ListTile(
                    leading: Icon(Icons.add),
                    title: Text('Yeni sekme'),
                  ),
                ),
                PopupMenuItem(
                  value: 'new_private',
                  child: const ListTile(
                    leading: Icon(Icons.visibility_off_outlined),
                    title: Text('Yeni gizli sekme'),
                  ),
                ),
                PopupMenuItem(
                  value: 'bookmark',
                  enabled: !tab.showHome && current != null,
                  child: ListTile(
                    leading: Icon(
                      bookmarked ? Icons.bookmark : Icons.bookmark_border,
                    ),
                    title: Text(bookmarked ? 'Kayıtlılardan çıkar' : 'Kaydet'),
                  ),
                ),
                PopupMenuItem(
                  value: 'share',
                  enabled: !tab.showHome && current != null,
                  child: const ListTile(
                    leading: Icon(Icons.share_outlined),
                    title: Text('Sayfayı paylaş'),
                  ),
                ),
                const PopupMenuItem(
                  value: 'bookmarks',
                  child: ListTile(
                    leading: Icon(Icons.bookmarks_outlined),
                    title: Text('Kaydedilenler'),
                  ),
                ),
                const PopupMenuItem(
                  value: 'history',
                  child: ListTile(
                    leading: Icon(Icons.history),
                    title: Text('Geçmiş'),
                  ),
                ),
                CheckedPopupMenuItem(
                  value: 'desktop',
                  checked: tab.desktopMode,
                  child: const Text('Masaüstü sitesi'),
                ),
                const PopupMenuItem(
                  value: 'home',
                  child: ListTile(
                    leading: Icon(Icons.home_outlined),
                    title: Text('Başlangıç sayfası'),
                  ),
                ),
              ],
            ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(2),
            child: tab.progress < 100 && !tab.showHome
                ? LinearProgressIndicator(value: tab.progress / 100, minHeight: 2)
                : const SizedBox(height: 2),
          ),
        ),
        body: Stack(
          children: [
            for (var i = 0; i < _tabs.length; i++)
              Offstage(
                offstage: i != _activeIndex || _tabs[i].showHome,
                child: WebViewWidget(
                  key: ValueKey(_tabs[i].id),
                  controller: _tabs[i].controller,
                ),
              ),
            if (tab.showHome) _StartPage(onOpen: _load),
          ],
        ),
        bottomNavigationBar: tab.showHome
            ? null
            : BottomAppBar(
                height: 56,
                padding: EdgeInsets.zero,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    IconButton(
                      tooltip: 'Geri',
                      icon: const Icon(Icons.arrow_back),
                      onPressed: () => unawaited(_goBack()),
                    ),
                    IconButton(
                      tooltip: 'İleri',
                      icon: const Icon(Icons.arrow_forward),
                      onPressed: tab.canGoForward
                          ? () => unawaited(tab.controller.goForward())
                          : null,
                    ),
                    Badge(
                      isLabelVisible: tab.pageMedia.isNotEmpty,
                      label: Text('${tab.pageMedia.length}'),
                      child: IconButton.filled(
                        tooltip: 'Bu sayfadan indir',
                        icon: Icon(
                          hasVideo
                              ? Icons.download_for_offline
                              : Icons.download,
                        ),
                        onPressed: () => unawaited(_showPageDownloads()),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Kaydedilenler',
                      icon: const Icon(Icons.bookmarks_outlined),
                      onPressed: () => unawaited(_openHistory(bookmarks: true)),
                    ),
                    IconButton(
                      tooltip: 'Başlangıç',
                      icon: const Icon(Icons.home_outlined),
                      onPressed: () {
                        setState(() => tab.showHome = true);
                        _persistTabs();
                      },
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Future<void> _onMenu(String value) async {
    final tab = _active;
    final current = tab.current;
    switch (value) {
      case 'new_tab':
        setState(() {
          _createTab(select: true);
          _syncAddressBar();
        });
      case 'new_private':
        setState(() {
          _createTab(incognito: true, select: true);
          _syncAddressBar();
        });
        _snack(
          'Uyarı: Android WebView çerez havuzunu paylaşır. Gizli sekme '
          'geçmişe yazılmaz ve kapatınca veriler temizlenir.',
        );
      case 'bookmark':
        if (current == null) return;
        final added = context.read<BrowserStore>().toggleBookmark(
          current.toString(),
          tab.title,
        );
        _snack(added ? 'Kaydedildi' : 'Kayıtlılardan çıkarıldı');
      case 'share':
        if (current != null) {
          await _app.bridge.shareText(current.toString(), subject: tab.title);
        }
      case 'bookmarks':
        await _openHistory(bookmarks: true);
      case 'history':
        await _openHistory(bookmarks: false);
      case 'desktop':
        await _toggleDesktop();
      case 'home':
        setState(() => tab.showHome = true);
        _persistTabs();
    }
  }
}

/// Hızlı erişim siteleri ve kaydedilenler.
class _StartPage extends StatelessWidget {
  const _StartPage({required this.onOpen});

  final void Function(Uri) onOpen;

  static const _shortcuts = [
    ('YouTube', 'https://m.youtube.com', Icons.smart_display_outlined),
    ('Instagram', 'https://www.instagram.com', Icons.camera_alt_outlined),
    ('TikTok', 'https://www.tiktok.com', Icons.music_note_outlined),
    ('X', 'https://x.com', Icons.alternate_email),
    ('Facebook', 'https://m.facebook.com', Icons.facebook),
    ('Vimeo', 'https://vimeo.com', Icons.videocam_outlined),
    ('SoundCloud', 'https://soundcloud.com', Icons.graphic_eq),
    ('Dailymotion', 'https://www.dailymotion.com', Icons.ondemand_video),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final store = context.watch<BrowserStore>();
    final bookmarks = store.bookmarks.take(12).toList();
    final recent = store.history.take(6).toList();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Hızlı erişim', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (final (name, url, icon) in _shortcuts)
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => onOpen(Uri.parse(url)),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircleAvatar(
                      backgroundColor: theme.colorScheme.secondaryContainer,
                      child: Icon(icon),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      name,
                      style: theme.textTheme.labelSmall,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
          ],
        ),
        if (bookmarks.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('Kaydedilenler', style: theme.textTheme.titleSmall),
          for (final entry in bookmarks)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.bookmark_outline),
              title: Text(
                entry.displayTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                Uri.tryParse(entry.url)?.host ?? entry.url,
                maxLines: 1,
              ),
              onTap: () => onOpen(Uri.parse(entry.url)),
            ),
        ],
        if (recent.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('Son ziyaretler', style: theme.textTheme.titleSmall),
          for (final entry in recent)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.history),
              title: Text(
                entry.displayTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              onTap: () => onOpen(Uri.parse(entry.url)),
            ),
        ],
        const SizedBox(height: 16),
        Text(
          'İpucu: Bir bağlantıya veya görsele uzun basarak indirebilir, '
          'yeni sekmede açabilir, paylaşabilir ya da kaydedebilirsiniz.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
