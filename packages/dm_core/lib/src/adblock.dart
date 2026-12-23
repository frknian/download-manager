/// Local, zero-dependency, user-controlled ad & tracker filter for the
/// built-in browser. Does not bypass TLS, intercept private traffic, or break
/// Google search / first-party media playback.
class AdBlocker {
  const AdBlocker._();

  /// Curated host suffixes derived from standard public filter lists
  /// (EasyList / Peter Lowe ad & tracker domains).
  static const List<String> blockedHostSuffixes = [
    'doubleclick.net',
    'googlesyndication.com',
    'googleadservices.com',
    'adservice.google.com',
    'pagead2.googlesyndication.com',
    'adnxs.com',
    'taboola.com',
    'outbrain.com',
    'criteo.com',
    'pubmatic.com',
    'rubiconproject.com',
    'openx.net',
    'amazon-adsystem.com',
    'popads.net',
    'popcash.net',
    'propellerads.com',
    'exoclick.com',
    'mgid.com',
    'revcontent.com',
    'scorecardresearch.com',
    'quantserve.com',
    'hotjar.com',
    'ads.yahoo.com',
    'advertising.com',
    'moatads.com',
    'adsrvr.org',
    'casalemedia.com',
    'media.net',
    'zedo.com',
    'adroll.com',
    'smartadserver.com',
  ];

  /// Conservative path fragments used strictly on third-party or ad hosts.
  static const List<String> _adPathPatterns = [
    '/pagead/',
    '/ads/ad-',
    '/adserver/',
    '/popunder',
  ];

  /// Normalizes a user-supplied domain/URL into a lowercase host without `www.`.
  static String normalizeHost(String raw) {
    final trimmed = raw.trim().toLowerCase();
    if (trimmed.isEmpty) return '';
    final uri = Uri.tryParse(
      trimmed.contains('://') ? trimmed : 'https://$trimmed',
    );
    final host = (uri?.host.isNotEmpty == true ? uri!.host : trimmed)
        .toLowerCase();
    return host.replaceFirst(RegExp(r'^www\.'), '');
  }

  /// Returns `true` when [host] matches or is a subdomain of [candidate].
  static bool _matchesHostOrSubdomain(String host, String candidate) {
    if (candidate.isEmpty) return false;
    return host == candidate || host.endsWith('.$candidate');
  }

  /// Returns `true` when [requestUrl] should be blocked for [pageUrl].
  ///
  /// Guarantees:
  /// - Never blocks when [enabled] is `false`.
  /// - Never blocks non-`http(s)` schemes.
  /// - Never blocks when [pageUrl] host is in [exceptions].
  /// - Never blocks first-party requests (same host or subdomain of [pageUrl]).
  /// - Never blocks Google search pages (`google.com/search`).
  static bool shouldBlock(
    Uri requestUrl, {
    Uri? pageUrl,
    bool enabled = true,
    Set<String> exceptions = const {},
  }) {
    if (!enabled) return false;
    if (!(requestUrl.isScheme('http') || requestUrl.isScheme('https'))) {
      return false;
    }

    final reqHost = normalizeHost(requestUrl.host);
    if (reqHost.isEmpty) return false;

    final pageHost = pageUrl != null ? normalizeHost(pageUrl.host) : '';
    if (pageHost.isNotEmpty) {
      for (final rawException in exceptions) {
        final normalized = normalizeHost(rawException);
        if (_matchesHostOrSubdomain(pageHost, normalized)) return false;
      }
      // First-party assets and same-domain subresources are never blocked.
      if (_matchesHostOrSubdomain(reqHost, pageHost) ||
          _matchesHostOrSubdomain(pageHost, reqHost)) {
        return false;
      }
    }

    // Never interfere with Google Search navigation/results.
    if (_matchesHostOrSubdomain(reqHost, 'google.com') &&
        requestUrl.path.startsWith('/search')) {
      return false;
    }

    for (final suffix in blockedHostSuffixes) {
      if (_matchesHostOrSubdomain(reqHost, suffix)) return true;
    }

    final pathLower = requestUrl.path.toLowerCase();
    for (final pattern in _adPathPatterns) {
      if (pathLower.contains(pattern)) return true;
    }

    return false;
  }
}

/// Top-level convenience alias for [AdBlocker.normalizeHost].
String normalizeAdblockHost(String raw) => AdBlocker.normalizeHost(raw);
