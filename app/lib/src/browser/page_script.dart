import 'dart:convert';

/// Sayfaya eklenen betiğin uygulamaya gönderdiği ileti.
sealed class PageMessage {
  const PageMessage();

  /// Bozuk veya tanınmayan iletide null.
  static PageMessage? parse(String raw) {
    final Object? json;
    try {
      json = jsonDecode(raw);
    } on FormatException {
      return null;
    }
    if (json is! Map<String, dynamic>) return null;
    switch (json['type']) {
      case 'media':
        final items = <PageMedia>[];
        for (final item in json['items'] as List<dynamic>? ?? const []) {
          if (item is! Map<String, dynamic>) continue;
          final url = _webUri(item['url']);
          if (url == null) continue;
          items.add(
            PageMedia(
              url: url,
              isAudio: item['kind'] == 'audio',
              poster: _webUri(item['poster']),
            ),
          );
        }
        return PageMediaFound(items);
      case 'hold':
        final link = _webUri(json['href']);
        final image = _webUri(json['image']);
        if (link == null && image == null) return null;
        return PageLongPress(
          link: link,
          image: image,
          text: (json['text'] as String? ?? '').trim(),
        );
    }
    return null;
  }

  static Uri? _webUri(Object? value) {
    if (value is! String) return null;
    final uri = Uri.tryParse(value);
    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) {
      return null;
    }
    return uri;
  }
}

/// Sayfadaki `<video>` / `<audio>` öğelerinin doğrudan adresleri. `blob:` adresli
/// akışlar (YouTube, Instagram) burada görünmez; onlar sayfa adresiyle yt-dlp'ye verilir.
final class PageMediaFound extends PageMessage {
  const PageMediaFound(this.items);
  final List<PageMedia> items;
}

final class PageMedia {
  const PageMedia({required this.url, this.isAudio = false, this.poster});
  final Uri url;
  final bool isAudio;
  final Uri? poster;
}

/// Bağlantıya veya görsele uzun basıldı.
final class PageLongPress extends PageMessage {
  const PageLongPress({this.link, this.image, this.text = ''});
  final Uri? link;
  final Uri? image;
  final String text;
}

/// Uygulamanın JavaScript kanalı adı.
const String pageChannelName = 'DMApp';

/// Sayfa yüklenince çalıştırılır. Medya öğelerini bildirir ve bağlantılara uzun basmayı
/// yakalar (WebView kendi bağlam menüsünü uygulamaya vermez). Bir sayfada iki kez
/// çalıştırılırsa ikincisi bir şey yapmaz.
const String pageScript =
    '''
(function () {
  if (window.__dmInstalled) return;
  window.__dmInstalled = true;
  var send = function (o) { try { $pageChannelName.postMessage(JSON.stringify(o)); } catch (e) {} };
  var abs = function (u) { try { return u ? new URL(u, location.href).href : null; } catch (e) { return null; } };
  var last = null;
  function scan() {
    var out = [], seen = {};
    document.querySelectorAll('video, audio, video source, audio source').forEach(function (el) {
      var media = el.closest('video, audio') || el;
      var u = abs(el.currentSrc || el.src || el.getAttribute('src'));
      if (!u || !/^https?:/.test(u) || seen[u]) return;
      seen[u] = 1;
      out.push({ url: u, kind: media.tagName.toLowerCase(), poster: abs(media.getAttribute('poster')) });
    });
    var key = JSON.stringify(out);
    if (key !== last) { last = key; send({ type: 'media', items: out }); }
  }
  var timer = null, held = 0, sx = 0, sy = 0;
  document.addEventListener('touchstart', function (e) {
    var t = e.target;
    if (!t || !t.closest || e.touches.length !== 1) return;
    var a = t.closest('a[href]'), img = t.closest('img');
    if (!a && !img) return;
    sx = e.touches[0].clientX; sy = e.touches[0].clientY;
    timer = setTimeout(function () {
      timer = null; held = Date.now();
      send({
        type: 'hold',
        href: a ? abs(a.getAttribute('href')) : null,
        text: a ? (a.innerText || a.title || '').slice(0, 200) : '',
        image: img ? abs(img.currentSrc || img.src) : null
      });
    }, 550);
  }, { passive: true });
  var cancel = function () { if (timer) { clearTimeout(timer); timer = null; } };
  document.addEventListener('touchmove', function (e) {
    if (Math.abs(e.touches[0].clientX - sx) > 10 || Math.abs(e.touches[0].clientY - sy) > 10) cancel();
  }, { passive: true });
  document.addEventListener('touchend', cancel, { passive: true });
  document.addEventListener('touchcancel', cancel, { passive: true });
  // Uzun basmanın ardından gelen tıklama sayfayı açmasın.
  document.addEventListener('click', function (e) {
    if (Date.now() - held < 800) { e.preventDefault(); e.stopPropagation(); }
  }, true);
  document.addEventListener('contextmenu', function (e) {
    var t = e.target;
    if (t && t.closest && (t.closest('a[href]') || t.closest('img'))) e.preventDefault();
  }, true);
  scan();
  setInterval(scan, 2500);
})();
''';
