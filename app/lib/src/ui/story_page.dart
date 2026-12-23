import 'dart:async';

import 'package:dm_core/dm_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_controller.dart';

/// Instagram hikaye görüntüleyici/indirici.
/// Varsayılan olarak oturumsuz herkese açık erişimi dener; platform giriş
/// zorunlu tutarsa bunu dürüstçe bildirir. İsteğe bağlı oturumlu kip ayrıdır.
class StoryPage extends StatefulWidget {
  const StoryPage({super.key});

  @override
  State<StoryPage> createState() => _StoryPageState();
}

class _StoryPageState extends State<StoryPage> {
  final _input = TextEditingController();
  String? _username;
  MediaInfo? _info;
  final Set<int> _selected = {};
  String? _error;
  bool _needsLogin = false;
  bool _loading = false;
  bool _useSession = false;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _fetch() async {
    final String username;
    try {
      username = instagramUsername(_input.text);
    } on FormatException catch (e) {
      setState(() => _error = e.message);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
      _needsLogin = false;
      _info = null;
      _selected.clear();
    });
    try {
      final app = context.read<AppController>();
      final info = _useSession
          ? await app.probeStories(username)
          : await app.probePublicStories(username);
      if (!mounted) return;
      setState(() {
        _username = username;
        _info = info;
        _selected.addAll(info.items.map((i) => i.index));
        if (info.items.isEmpty) {
          _error = '@$username için şu an yayında hikaye yok.';
        }
      });
    } on DownloadException catch (e) {
      if (!mounted) return;
      final login =
          e.message == instagramLoginMessage ||
          e.message == instagramPublicLoginRequiredMessage ||
          e.message.toLowerCase().contains('login') ||
          e.message.toLowerCase().contains('giriş');
      setState(() {
        _error = login
            ? (_useSession
                  ? instagramLoginMessage
                  : instagramPublicLoginRequiredMessage)
            : e.message;
        _needsLogin = login;
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _download() async {
    final info = _info;
    final username = _username;
    if (info == null || username == null) return;
    final items = info.items.where((i) => _selected.contains(i.index)).toList();
    final messenger = ScaffoldMessenger.of(context);
    final count = await context.read<AppController>().addStories(
      username,
      items,
    );
    messenger.showSnackBar(
      SnackBar(content: Text('$count hikaye indirme listesine eklendi')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final info = _info;
    return Scaffold(
      appBar: AppBar(title: const Text('Instagram hikayeleri')),
      floatingActionButton: info == null || _selected.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () => unawaited(_download()),
              icon: const Icon(Icons.download),
              label: Text('${_selected.length} hikayeyi indir'),
            ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(
                value: false,
                icon: Icon(Icons.public, size: 18),
                label: Text('Oturumsuz dene'),
              ),
              ButtonSegment(
                value: true,
                icon: Icon(Icons.person_outline, size: 18),
                label: Text('Oturumlu (isteğe bağlı)'),
              ),
            ],
            selected: {_useSession},
            onSelectionChanged: (value) => setState(() {
              _useSession = value.single;
              _error = null;
              _needsLogin = false;
            }),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _input,
            autocorrect: false,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              labelText: 'Kullanıcı adı veya profil bağlantısı',
              hintText: '@kullaniciadi',
              prefixIcon: const Icon(Icons.alternate_email),
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                tooltip: 'Hikayeleri getir',
                icon: const Icon(Icons.search),
                onPressed: _loading ? null : () => unawaited(_fetch()),
              ),
            ),
            onSubmitted: (_) => unawaited(_fetch()),
          ),
          const SizedBox(height: 8),
          Text(
            _useSession
                ? 'Uygulama tarayıcısındaki kendi Instagram oturumunuzu '
                      'kullanır. Yalnızca hesabınızın görebildiği hikayeler '
                      'listelenir.'
                : 'Hesap/çerez kullanmadan yalnızca platformun oturumsuz '
                      'erişime izin verdiği herkese açık hikayeler denenir. '
                      'Instagram çoğu zaman giriş zorunlu tutar; gizli '
                      'hesaplara veya erişim kontrollerine müdahale edilmez.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (_error != null)
            Card(
              color: theme.colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.info_outline,
                          color: theme.colorScheme.onErrorContainer,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _error!,
                            style: TextStyle(
                              color: theme.colorScheme.onErrorContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_needsLogin) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          if (!_useSession)
                            OutlinedButton(
                              onPressed: () =>
                                  setState(() => _useSession = true),
                              child: const Text('Oturumlu kipe geç'),
                            ),
                          FilledButton(
                            onPressed: () =>
                                context.read<AppController>().openInBrowser(
                                  Uri.parse(
                                    'https://www.instagram.com/accounts/login/',
                                  ),
                                ),
                            child: const Text('Tarayıcıda giriş yap'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          if (info != null && info.items.isNotEmpty) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    '@$_username  •  ${info.items.length} hikaye',
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() {
                    if (_selected.length == info.items.length) {
                      _selected.clear();
                    } else {
                      _selected.addAll(info.items.map((i) => i.index));
                    }
                  }),
                  child: Text(
                    _selected.length == info.items.length
                        ? 'Seçimi kaldır'
                        : 'Tümünü seç',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: info.items.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                childAspectRatio: 9 / 16,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
              ),
              itemBuilder: (context, index) {
                final item = info.items[index];
                final selected = _selected.contains(item.index);
                return _StoryTile(
                  item: item,
                  selected: selected,
                  onTap: () => setState(() {
                    if (!_selected.remove(item.index)) {
                      _selected.add(item.index);
                    }
                  }),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _StoryTile extends StatelessWidget {
  const _StoryTile({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final MediaItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final thumb = item.thumbnail;
    final duration = item.duration;
    return Semantics(
      selected: selected,
      label: item.isVideo
          ? 'Video hikaye ${item.index}'
          : 'Fotoğraf hikaye ${item.index}',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (thumb != null)
                Image.network(
                  thumb,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) =>
                      ColoredBox(color: colors.surfaceContainerHighest),
                )
              else
                ColoredBox(color: colors.surfaceContainerHighest),
              if (selected)
                DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: colors.primary, width: 3),
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              Positioned(
                top: 6,
                right: 6,
                child: Icon(
                  selected ? Icons.check_circle : Icons.radio_button_unchecked,
                  color: selected ? colors.primary : Colors.white,
                ),
              ),
              Positioned(
                left: 6,
                bottom: 6,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          item.isVideo ? Icons.videocam : Icons.photo,
                          size: 14,
                          color: Colors.white,
                        ),
                        if (duration != null) ...[
                          const SizedBox(width: 4),
                          Text(
                            '${duration.round()} sn',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
