import 'dart:convert';

import 'package:dm_core/dm_core.dart';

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
          final kindStr = (item['kind'] as String? ?? 'video').toLowerCase();
          final kind = switch (kindStr) {
            'audio' => DetectedMediaKind.audio,
            'image' || 'img' => DetectedMediaKind.image,
            'hls' => DetectedMediaKind.hls,
            'dash' => DetectedMediaKind.dash,
            _ => DetectedMediaKind.video,
          };
          final rawWidth = item['width'];
          final rawHeight = item['height'];
          final rawDuration = item['duration'];
          items.add(
            PageMedia(
              url: url,
              kind: kind,
              isAudio: kind == DetectedMediaKind.audio,
              poster: _webUri(item['poster']),
              title: (item['title'] as String?)?.trim(),
              width: rawWidth is num && rawWidth > 0 ? rawWidth.round() : null,
              height:
                  rawHeight is num && rawHeight > 0 ? rawHeight.round() : null,
              durationSeconds:
                  rawDuration is num && rawDuration.isFinite && rawDuration > 0
                      ? rawDuration.toDouble()
                      : null,
            ),
          );
        }
        return PageMediaFound(items);
      case 'adblocked':
        final count = json['count'];
        if (count is int && count >= 0) return PageAdBlocked(count);
        return null;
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

/// Sayfadaki doğrudan veya dinamik ağ üzerinden algılanan medya öğeleri.
final class PageMediaFound extends PageMessage {
  const PageMediaFound(this.items);
  final List<PageMedia> items;
}

/// Sayfa içi yerel reklam engelleyici tarafından engellenen istek sayısı.
final class PageAdBlocked extends PageMessage {
  const PageAdBlocked(this.count);
  final int count;
}

final class PageMedia {
  const PageMedia({
    required this.url,
    this.kind = DetectedMediaKind.video,
    this.isAudio = false,
    this.poster,
    this.title,
    this.width,
    this.height,
    this.durationSeconds,
  });

  final Uri url;
  final DetectedMediaKind kind;
  final bool isAudio;
  final Uri? poster;
  final String? title;
  final int? width;
  final int? height;
  final double? durationSeconds;

  DetectedMediaItem toDetectedItem({String? fallbackTitle}) {
    final ext = url.path.toLowerCase();
    final resolvedKind = ext.endsWith('.m3u8')
        ? DetectedMediaKind.hls
        : ext.endsWith('.mpd')
        ? DetectedMediaKind.dash
        : kind;
    return DetectedMediaItem(
      url: url,
      kind: resolvedKind,
      title: (title?.isNotEmpty == true) ? title : fallbackTitle,
      height: height,
      width: width,
      durationSeconds: durationSeconds,
      posterUrl: poster,
    );
  }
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

/// Varsayılan betik (geriye uyumluluk için).
String get pageScript => buildPageScript(
  adblockEnabled: true,
  blockedHosts: AdBlocker.blockedHostSuffixes,
);

/// Sayfa yüklenince çalıştırılan JS betiği:
/// - `<video>`, `<audio>`, `<source>`, anlamlı `<img>` (≥200px) tarar.
/// - Dinamik `fetch` / `XMLHttpRequest` medya adaylarını (.mp4/.webm/.mp3/.m3u8/.mpd vb.) yakalar.
/// - [adblockEnabled] açıksa ve site istisna değilse bilinen 3. taraf reklam
///   alan adlarını engeller ve yaygın reklam kapsayıcılarını gizler.
/// - Bağlantı/görsel uzun basmayı bildirir.
String buildPageScript({
  required bool adblockEnabled,
  required List<String> blockedHosts,
}) {
  final hostsJson = jsonEncode(blockedHosts);
  return '''
(function () {
  if (window.__dmInstalled) return;
  window.__dmInstalled = true;
  var adblockOn = ${adblockEnabled ? 'true' : 'false'};
  var blockedHosts = $hostsJson;
  var adCount = 0;
  var send = function (o) { try { $pageChannelName.postMessage(JSON.stringify(o)); } catch (e) {} };
  var abs = function (u) { try { return u ? new URL(u, location.href).href : null; } catch (e) { return null; } };
  var mediaRe = /\\.(mp4|webm|mkv|mov|m4v|mp3|m4a|aac|flac|wav|ogg|opus|m3u8|mpd|jpe?g|png|webp|gif)(\\?|#|\$)/i;
  var netMedia = {};
  function isBlockedAd(rawUrl) {
    if (!adblockOn || !rawUrl) return false;
    try {
      var u = new URL(rawUrl, location.href);
      if (u.protocol !== 'http:' && u.protocol !== 'https:') return false;
      var reqHost = u.hostname.toLowerCase().replace(/^www\\./, '');
      var pageHost = (location.hostname || '').toLowerCase().replace(/^www\\./, '');
      if (pageHost && (reqHost === pageHost || reqHost.endsWith('.' + pageHost))) return false;
      if (reqHost.indexOf('google.com') >= 0 && u.pathname.indexOf('/search') === 0) return false;
      for (var i = 0; i < blockedHosts.length; i++) {
        var h = blockedHosts[i];
        if (reqHost === h || reqHost.endsWith('.' + h)) return true;
      }
      var p = u.pathname.toLowerCase();
      return p.indexOf('/pagead/') >= 0 || p.indexOf('/ads/ad-') >= 0 || p.indexOf('/adserver/') >= 0 || p.indexOf('/popunder') >= 0;
    } catch (e) { return false; }
  }
  function noteAdBlocked() {
    adCount++;
    send({ type: 'adblocked', count: adCount });
  }
  function hideAdBoxes() {
    if (!adblockOn) return;
    try {
      document.querySelectorAll('ins.adsbygoogle, [id^="google_ads_"], .adsbygoogle').forEach(function (el) {
        if (el.style.display !== 'none') { el.style.display = 'none'; }
      });
    } catch (e) {}
  }
  function kindFromUrl(u, fallback) {
    var l = (u || '').toLowerCase();
    if (/\\.m3u8(\\?|#|\$)/.test(l)) return 'hls';
    if (/\\.mpd(\\?|#|\$)/.test(l)) return 'dash';
    if (/\\.(mp3|m4a|aac|flac|wav|ogg|opus)(\\?|#|\$)/.test(l)) return 'audio';
    if (/\\.(jpe?g|png|webp|gif)(\\?|#|\$)/.test(l)) return 'image';
    return fallback || 'video';
  }
  function recordNetMedia(rawUrl) {
    var u = abs(rawUrl);
    if (!u || !/^https?:/.test(u) || !mediaRe.test(u)) return;
    if (isBlockedAd(u)) return;
    netMedia[u] = { url: u, kind: kindFromUrl(u, 'video') };
  }
  if (typeof window.fetch === 'function') {
    var origFetch = window.fetch;
    window.fetch = function (input, init) {
      var u = typeof input === 'string' ? input : (input && input.url);
      if (isBlockedAd(u)) {
        noteAdBlocked();
        return Promise.resolve(new Response('', { status: 204 }));
      }
      recordNetMedia(u);
      return origFetch.apply(this, arguments);
    };
  }
  if (window.XMLHttpRequest && XMLHttpRequest.prototype) {
    var origOpen = XMLHttpRequest.prototype.open;
    XMLHttpRequest.prototype.open = function (method, url) {
      if (isBlockedAd(url)) {
        noteAdBlocked();
        this.__dmBlocked = true;
      } else {
        recordNetMedia(url);
      }
      return origOpen.apply(this, arguments);
    };
    var origSend = XMLHttpRequest.prototype.send;
    XMLHttpRequest.prototype.send = function () {
      if (this.__dmBlocked) return;
      return origSend.apply(this, arguments);
    };
  }
  var last = null;
  function scan() {
    hideAdBoxes();
    var out = [], seen = {};
    function push(entry) {
      if (!entry || !entry.url || !/^https?:/.test(entry.url) || seen[entry.url]) return;
      seen[entry.url] = 1;
      out.push(entry);
    }
    document.querySelectorAll('video, audio, video source, audio source').forEach(function (el) {
      var media = el.closest('video, audio') || el;
      var u = abs(el.currentSrc || el.src || el.getAttribute('src'));
      if (!u) return;
      var fallback = media.tagName.toLowerCase() === 'audio' ? 'audio' : 'video';
      push({
        url: u,
        kind: kindFromUrl(u, fallback),
        poster: abs(media.getAttribute('poster')),
        width: media.videoWidth || 0,
        height: media.videoHeight || 0,
        duration: (isFinite(media.duration) && media.duration > 0) ? media.duration : 0,
        title: (media.getAttribute('title') || document.title || '').slice(0, 120)
      });
    });
    document.querySelectorAll('img').forEach(function (img) {
      var w = img.naturalWidth || 0, h = img.naturalHeight || 0;
      if (w < 200 && h < 200) return;
      var u = abs(img.currentSrc || img.src);
      if (!u || isBlockedAd(u)) return;
      push({
        url: u,
        kind: 'image',
        width: w,
        height: h,
        title: (img.alt || '').slice(0, 100)
      });
    });
    Object.keys(netMedia).forEach(function (k) { push(netMedia[k]); });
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
}
