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

/// Uygulama içi tarayıcı (Android). Sayfadaki videoları ve dosya bağlantılarını yakalar,
/// indirme seçeneklerini sunar.
class BrowserPage extends StatefulWidget {
  const BrowserPage({super.key});

  @override
  State<BrowserPage> createState() => _BrowserPageState();
}

class _BrowserPageState extends State<BrowserPage> {
  late final WebViewController _web;
  final _address = TextEditingController();
  final _addressFocus = FocusNode();
  StreamSubscription<Uri>? _requests;

  Uri? _current;
  String _title = '';
  int _progress = 100;
  bool _canGoForward = false;
  bool _showHome = true;
  bool _incognito = false;
  bool _desktopMode = false;
  List<PageMedia> _pageMedia = const [];

  AppController get _app => context.read<AppController>();

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel(pageChannelName, onMessageReceived: _onMessage)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (url) => _onUrl(url, started: true),
          onUrlChange: (change) {
            if (change.url != null) _onUrl(change.url!);
          },
          onProgress: (value) {
            if (mounted) setState(() => _progress = value);
          },
          onPageFinished: (_) => unawaited(_onPageFinished()),
          onNavigationRequest: _onNavigationRequest,
        ),
      );
    _applyPrivacy();
    _requests = _app.browserRequests.listen(_load);
  }

  /// Gizlilik ayarlarını WebView'a uygular.
  void _applyPrivacy() {
    final platform = _web.platform;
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
    if (_incognito) unawaited(_wipeSession());
    _address.dispose();
    _addressFocus.dispose();
    super.dispose();
  }

  void _onUrl(String url, {bool started = false}) {
    final uri = Uri.tryParse(url);
    if (uri == null || !mounted) return;
    setState(() {
      _current = uri;
      if (started) _pageMedia = const [];
      if (!_addressFocus.hasFocus) _address.text = url;
    });
    unawaited(_updateNavState());
  }

  Future<void> _onPageFinished() async {
    try {
      await _web.runJavaScript(pageScript);
    } on PlatformException {
      // Bazı sayfalar (ör. hata sayfası) betiği kabul etmez.
    }
    final title = await _web.getTitle() ?? '';
    if (!mounted) return;
    setState(() => _title = title);
    final url = _current;
    if (url != null && !_incognito && _app.settings.saveHistory) {
      context.read<BrowserStore>().recordVisit(url.toString(), title);
    }
    await _updateNavState();
  }

  Future<void> _updateNavState() async {
    final forward = await _web.canGoForward();
    if (mounted) {
      setState(() {
        _canGoForward = forward;
      });
    }
  }

  NavigationDecision _onNavigationRequest(NavigationRequest request) {
    final uri = Uri.tryParse(request.url);
    if (uri == null) return NavigationDecision.prevent;
    if (!(uri.isScheme('http') ||
        uri.isScheme('https') ||
        uri.isScheme('about') ||
        uri.isScheme('data') ||
        uri.isScheme('blob'))) {
      // intent://, market:// gibi adresler başka uygulamaya aittir; açılmaz.
      _snack('Bu bağlantı tarayıcıda açılamıyor');
      return NavigationDecision.prevent;
    }
    if (request.isMainFrame &&
        (uri.isScheme('http') || uri.isScheme('https')) &&
        looksLikeFileUrl(uri)) {
      unawaited(_offerDownload(uri));
      return NavigationDecision.prevent;
    }
    return NavigationDecision.navigate;
  }

  void _onMessage(JavaScriptMessage message) {
    switch (PageMessage.parse(message.message)) {
      case PageMediaFound(:final items):
        if (mounted) setState(() => _pageMedia = items);
      case final PageLongPress press:
        unawaited(_showLinkMenu(press));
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

  /// Dosya bağlantısı: ayara göre seçenek sorar veya doğrudan indirir.
  Future<void> _offerDownload(Uri url, {bool asMedia = false}) async {
    if (!_app.settings.askBeforeDownload && !asMedia) {
      try {
        await _app.addFromBrowser(
          url,
          page: _current,
          userAgent: _desktopMode ? desktopUserAgent : null,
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
      page: _current,
      title: asMedia ? _title : null,
      asMedia: asMedia,
      userAgent: _desktopMode ? desktopUserAgent : null,
    );
  }

  void _load(Uri url) {
    setState(() {
      _showHome = false;
      _current = url;
      _address.text = url.toString();
    });
    _addressFocus.unfocus();
    unawaited(_web.loadRequest(url));
  }

  void _submitAddress(String text) {
    if (text.trim().isEmpty) return;
    _load(resolveAddressInput(text, _app.settings.searchEngine.search));
  }

  Future<void> _goBack() async {
    if (await _web.canGoBack()) {
      await _web.goBack();
    } else if (!_showHome) {
      setState(() => _showHome = true);
    }
  }

  Future<void> _wipeSession() async {
    await _web.clearCache();
    await _web.clearLocalStorage();
    await _app.bridge.clearBrowserData(cookies: true, storage: true);
    await _app.deleteCookieFiles();
  }

  Future<void> _toggleIncognito() async {
    if (_incognito) {
      await _wipeSession();
      _snack('Gizli mod kapandı; bu oturumun çerezleri ve verileri silindi');
    } else {
      _snack(
        'Gizli mod: geçmiş kaydedilmez, kapatınca çerezler ve site verileri '
        'silinir',
      );
    }
    if (mounted) setState(() => _incognito = !_incognito);
  }

  Future<void> _toggleDesktop() async {
    setState(() => _desktopMode = !_desktopMode);
    await _web.setUserAgent(_desktopMode ? desktopUserAgent : null);
    if (!_showHome) await _web.reload();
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
                  leading: const Icon(Icons.download),
                  title: const Text('Bağlantıyı indir'),
                  onTap: () {
                    close();
                    unawaited(
                      DownloadSheet.show(
                        context,
                        url: link,
                        page: _current,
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
                      DownloadSheet.show(context, url: image, page: _current),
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
      await _app.addFromBrowser(link, page: _current, paused: true);
      _snack('İndirme listesine eklendi');
    } on DownloadException catch (e) {
      _snack(e.message);
    }
  }

  /// İndir düğmesi: sayfanın videosu ve sayfada bulunan doğrudan medya dosyaları.
  Future<void> _showPageDownloads() async {
    final page = _current;
    if (page == null || _showHome) return;
    final media = _pageMedia;
    if (media.isEmpty) {
      await _offerDownload(page, asMedia: isMediaSupported);
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            if (isMediaSupported)
              ListTile(
                leading: const Icon(Icons.smart_display_outlined),
                title: const Text('Sayfadaki videoyu indir'),
                subtitle: const Text('Kalite seçerek, sesle birlikte'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  unawaited(_offerDownload(page, asMedia: true));
                },
              ),
            for (final item in media)
              ListTile(
                leading: Icon(
                  item.isAudio ? Icons.audiotrack : Icons.movie_outlined,
                ),
                title: Text(
                  item.url.pathSegments.lastOrNull ?? item.url.host,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(item.url.host),
                onTap: () {
                  Navigator.pop(sheetContext);
                  unawaited(_offerDownload(item.url));
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<BrowserStore>();
    final current = _current;
    final bookmarked =
        current != null && store.isBookmarked(current.toString());
    final hasVideo =
        !_showHome &&
        current != null &&
        (_pageMedia.isNotEmpty || isLikelyMediaUrl(current));
    final theme = Theme.of(context);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_goBack());
      },
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: _incognito ? theme.colorScheme.inverseSurface : null,
          foregroundColor: _incognito
              ? theme.colorScheme.onInverseSurface
              : null,
          titleSpacing: 8,
          leading: _incognito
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
              hintText: 'Ara veya adres yazın',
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
              tooltip: _showHome ? 'Yenile' : 'Yenile',
              icon: const Icon(Icons.refresh),
              onPressed: _showHome ? null : () => unawaited(_web.reload()),
            ),
            PopupMenuButton<String>(
              onSelected: (value) => unawaited(_onMenu(value)),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'bookmark',
                  enabled: !_showHome && current != null,
                  child: ListTile(
                    leading: Icon(
                      bookmarked ? Icons.bookmark : Icons.bookmark_border,
                    ),
                    title: Text(bookmarked ? 'Kayıtlılardan çıkar' : 'Kaydet'),
                  ),
                ),
                PopupMenuItem(
                  value: 'share',
                  enabled: !_showHome && current != null,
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
                  value: 'incognito',
                  checked: _incognito,
                  child: const Text('Gizli mod'),
                ),
                CheckedPopupMenuItem(
                  value: 'desktop',
                  checked: _desktopMode,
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
            child: _progress < 100 && !_showHome
                ? LinearProgressIndicator(value: _progress / 100, minHeight: 2)
                : const SizedBox(height: 2),
          ),
        ),
        body: Stack(
          children: [
            Offstage(
              offstage: _showHome,
              child: WebViewWidget(controller: _web),
            ),
            if (_showHome) _StartPage(onOpen: _load),
          ],
        ),
        bottomNavigationBar: _showHome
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
                      onPressed: _canGoForward
                          ? () => unawaited(_web.goForward())
                          : null,
                    ),
                    Badge(
                      isLabelVisible: _pageMedia.isNotEmpty,
                      label: Text('${_pageMedia.length}'),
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
                      onPressed: () => setState(() => _showHome = true),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Future<void> _onMenu(String value) async {
    final current = _current;
    switch (value) {
      case 'bookmark':
        if (current == null) return;
        final added = context.read<BrowserStore>().toggleBookmark(
          current.toString(),
          _title,
        );
        _snack(added ? 'Kaydedildi' : 'Kayıtlılardan çıkarıldı');
      case 'share':
        if (current != null) {
          await _app.bridge.shareText(current.toString(), subject: _title);
        }
      case 'bookmarks':
        await _openHistory(bookmarks: true);
      case 'history':
        await _openHistory(bookmarks: false);
      case 'incognito':
        await _toggleIncognito();
      case 'desktop':
        await _toggleDesktop();
      case 'home':
        setState(() => _showHome = true);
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
          'paylaşabilir ya da kaydedebilirsiniz. Video sayfalarında alttaki '
          'indir düğmesi kalite seçtirir.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
