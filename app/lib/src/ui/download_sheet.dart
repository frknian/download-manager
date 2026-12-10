import 'dart:async';

import 'package:dm_core/dm_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../app_controller.dart';
import '../browser/browser_store.dart';
import '../format.dart';

/// Kullanıcının seçtiği kalite: [height] null ise en iyisi.
@immutable
class QualityChoice {
  const QualityChoice.video([this.height]) : format = MediaFormat.mp4;
  const QualityChoice.audio() : format = MediaFormat.mp3, height = null;

  final MediaFormat format;
  final int? height;

  @override
  bool operator ==(Object other) =>
      other is QualityChoice &&
      other.format == format &&
      other.height == height;

  @override
  int get hashCode => Object.hash(format, height);
}

/// Tarayıcıdan bir adres için indirme seçenekleri: İndir, Listeye ekle, Paylaş, Kaydet.
/// [asMedia] ise adres video sayfası olarak yt-dlp ile indirilir ve kaliteler gösterilir.
class DownloadSheet extends StatefulWidget {
  const DownloadSheet({
    super.key,
    required this.url,
    this.page,
    this.title,
    this.asMedia = false,
    this.userAgent,
  });

  final Uri url;

  /// İndirmenin başladığı sayfa: Referer ve çerezler için.
  final Uri? page;
  final String? title;
  final bool asMedia;
  final String? userAgent;

  /// Alt sayfa olarak açar.
  static Future<void> show(
    BuildContext context, {
    required Uri url,
    Uri? page,
    String? title,
    bool asMedia = false,
    String? userAgent,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => DownloadSheet(
        url: url,
        page: page,
        title: title,
        asMedia: asMedia,
        userAgent: userAgent,
      ),
    );
  }

  @override
  State<DownloadSheet> createState() => _DownloadSheetState();
}

class _DownloadSheetState extends State<DownloadSheet> {
  late bool _media = widget.asMedia && isMediaSupported;
  late final TextEditingController _name = TextEditingController(
    text: widget.asMedia ? '' : _guessName(widget.url),
  );
  late QualityChoice _choice;
  MediaInfo? _info;
  String? _probeError;
  bool _probing = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final settings = context.read<AppController>().settings;
    _choice = settings.mediaFormat == MediaFormat.mp3
        ? const QualityChoice.audio()
        : QualityChoice.video(settings.mediaMaxHeight);
    if (_media) unawaited(_probe());
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  static String _guessName(Uri url) {
    final segments = url.pathSegments.where((s) => s.isNotEmpty);
    return segments.isEmpty ? '' : Uri.decodeComponent(segments.last);
  }

  Future<void> _probe() async {
    final controller = context.read<AppController>();
    setState(() {
      _probing = true;
      _probeError = null;
    });
    try {
      final cookies = await controller.cookiesFileFor(
        widget.page ?? widget.url,
      );
      final info = await controller.probeVideo(
        widget.url,
        cookiesFile: cookies,
      );
      if (!mounted) return;
      setState(() {
        _info = info;
        // Tercih edilen kalite bu videoda yoksa en yakın düşük kalite seçilir.
        final wanted = _choice.height;
        if (_choice.format == MediaFormat.mp4 &&
            wanted != null &&
            info.qualities.isNotEmpty &&
            !info.qualities.any((q) => q.height == wanted)) {
          final lower = info.qualities.where((q) => q.nominalHeight <= wanted);
          _choice = QualityChoice.video(
            lower.isEmpty ? info.qualities.last.height : lower.first.height,
          );
        }
      });
    } on DownloadException catch (e) {
      if (mounted) setState(() => _probeError = e.message);
    } finally {
      if (mounted) setState(() => _probing = false);
    }
  }

  Future<void> _download({required bool paused}) async {
    final controller = context.read<AppController>();
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      MediaOptions? media;
      if (_media) {
        media = MediaOptions(format: _choice.format, maxHeight: _choice.height);
        final preferred = _info?.qualities
            .where((q) => q.height == _choice.height)
            .firstOrNull
            ?.nominalHeight;
        unawaited(
          controller.updateSettings((s) {
            s.mediaFormat = _choice.format;
            if (_choice.format == MediaFormat.mp4) {
              s.mediaMaxHeight = preferred ?? _choice.height;
            }
          }),
        );
      }
      final name = _name.text.trim();
      await controller.addFromBrowser(
        widget.url,
        page: widget.page,
        media: media,
        fileName: _media || name.isEmpty ? null : name,
        userAgent: widget.userAgent,
        paused: paused,
      );
      navigator.pop();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            paused ? 'İndirme listesine eklendi' : 'İndirme başladı',
          ),
        ),
      );
    } on DownloadException catch (e) {
      if (mounted) setState(() => _busy = false);
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final store = context.watch<BrowserStore>();
    final bookmarked = store.isBookmarked(widget.url.toString());
    final title = _info?.title ?? widget.title;
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(info: _info, title: title, url: widget.url),
            const SizedBox(height: 12),
            if (isMediaSupported)
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                    value: false,
                    icon: Icon(Icons.insert_drive_file_outlined),
                    label: Text('Dosya'),
                  ),
                  ButtonSegment(
                    value: true,
                    icon: Icon(Icons.movie_outlined),
                    label: Text('Video / Ses'),
                  ),
                ],
                selected: {_media},
                onSelectionChanged: (value) {
                  setState(() => _media = value.single);
                  if (_media && _info == null && !_probing) unawaited(_probe());
                },
              ),
            const SizedBox(height: 8),
            if (_media) ..._qualityList(theme) else _fileFields(),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _busy || (_media && _probing)
                  ? null
                  : () => unawaited(_download(paused: false)),
              icon: const Icon(Icons.download),
              label: const Text('İndir'),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _busy
                        ? null
                        : () => unawaited(_download(paused: true)),
                    icon: const Icon(Icons.playlist_add),
                    label: const Text('Listeye ekle'),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.outlined(
                  tooltip: 'Paylaş',
                  onPressed: () => unawaited(
                    context.read<AppController>().bridge.shareText(
                      widget.url.toString(),
                      subject: title,
                    ),
                  ),
                  icon: const Icon(Icons.share_outlined),
                ),
                IconButton.outlined(
                  tooltip: bookmarked ? 'Kayıtlılardan çıkar' : 'Kaydet',
                  isSelected: bookmarked,
                  onPressed: () => store.toggleBookmark(
                    widget.url.toString(),
                    title ?? widget.url.host,
                  ),
                  icon: const Icon(Icons.bookmark_border),
                  selectedIcon: const Icon(Icons.bookmark),
                ),
                IconButton.outlined(
                  tooltip: 'Bağlantıyı kopyala',
                  onPressed: () => unawaited(
                    Clipboard.setData(
                      ClipboardData(text: widget.url.toString()),
                    ),
                  ),
                  icon: const Icon(Icons.link),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _fileFields() {
    return TextField(
      controller: _name,
      decoration: const InputDecoration(
        labelText: 'Dosya adı',
        helperText: 'Boş bırakılırsa sunucudan öğrenilir.',
      ),
    );
  }

  List<Widget> _qualityList(ThemeData theme) {
    final info = _info;
    final choices = <(QualityChoice, String, String?)>[];
    if (info != null && info.qualities.isNotEmpty) {
      final best = info.qualities.first;
      choices.add((
        const QualityChoice.video(),
        'En iyi (${best.label})',
        _size(best.estimatedBytes),
      ));
      for (final q in info.qualities) {
        choices.add((
          QualityChoice.video(q.height),
          q.label,
          _size(q.estimatedBytes),
        ));
      }
    } else {
      choices.add((const QualityChoice.video(), 'En iyi', null));
      for (final h in const [1080, 720, 480, 360]) {
        choices.add((QualityChoice.video(h), 'En fazla ${h}p', null));
      }
    }
    choices.add((const QualityChoice.audio(), 'Yalnızca ses (MP3)', null));
    if (!choices.any((c) => c.$1 == _choice)) {
      _choice = choices.first.$1;
    }
    return [
      if (_probing)
        const ListTile(
          leading: SizedBox.square(
            dimension: 24,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          title: Text('Kaliteler okunuyor…'),
        ),
      if (_probeError != null)
        ListTile(
          leading: Icon(Icons.info_outline, color: theme.colorScheme.error),
          title: Text(_probeError!),
          subtitle: const Text('Seçim üst sınır olarak uygulanır.'),
          trailing: IconButton(
            tooltip: 'Yeniden dene',
            icon: const Icon(Icons.refresh),
            onPressed: () => unawaited(_probe()),
          ),
        ),
      for (final (choice, label, size) in choices)
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            choice == _choice
                ? Icons.radio_button_checked
                : Icons.radio_button_unchecked,
            color: choice == _choice ? theme.colorScheme.primary : null,
          ),
          title: Text(label),
          trailing: size == null ? null : Text(size),
          onTap: () => setState(() => _choice = choice),
        ),
    ];
  }

  static String? _size(int? bytes) =>
      bytes == null ? null : '~${formatBytes(bytes)}';
}

class _Header extends StatelessWidget {
  const _Header({required this.info, required this.title, required this.url});

  final MediaInfo? info;
  final String? title;
  final Uri url;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final thumb = info?.thumbnail;
    final duration = info?.duration;
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            width: 96,
            height: 54,
            child: thumb == null
                ? ColoredBox(
                    color: theme.colorScheme.surfaceContainerHighest,
                    child: const Icon(Icons.download_outlined),
                  )
                : Image.network(
                    thumb,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const Icon(Icons.movie_outlined),
                  ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title?.isNotEmpty == true ? title! : url.host,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall,
              ),
              Text(
                [
                  url.host,
                  if (duration != null)
                    formatDuration(Duration(seconds: duration.round())),
                ].join('  •  '),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
