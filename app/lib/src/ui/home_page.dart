import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:dm_core/dm_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_controller.dart';
import '../browser/browser_page.dart';
import 'add_download_dialog.dart';
import 'download_detail.dart';
import 'download_tile.dart';
import 'logo.dart';
import 'settings_page.dart';
import 'story_page.dart';

/// İndirme listesinin süzgeci.
enum DownloadFilter {
  all('Tümü'),
  active('Sürenler'),
  paused('Duraklatılan'),
  completed('Tamamlanan'),
  failed('Hatalı');

  const DownloadFilter(this.label);
  final String label;

  bool matches(DownloadTask task) => switch (this) {
    all => true,
    active => task.state.isActive || task.state == DownloadState.queued,
    paused => task.state == DownloadState.paused,
    completed => task.state == DownloadState.completed,
    failed =>
      task.state == DownloadState.failed ||
          task.state == DownloadState.canceled,
  };
}

/// Uygulama içi tarayıcı ve hikaye indirici yalnızca Android'de: WebView eklentisi
/// Windows ve Linux'u desteklemiyor, masaüstünde Chrome eklentisi var.
bool get mobileFeatures => Platform.isAndroid;

/// Bu genişliğin üstünde liste + yan panel gösterilir.
const double wideLayoutBreakpoint = 840;

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  StreamSubscription<String>? _incoming;
  StreamSubscription<Uri>? _browserRequests;
  AppLifecycleListener? _lifecycle;
  String? _selectedId;
  int _tab = 0;
  DownloadFilter _filter = DownloadFilter.all;
  DownloadCategory? _category;
  String _query = '';
  bool _searching = false;

  @override
  void initState() {
    super.initState();
    final controller = context.read<AppController>();
    _incoming = controller.incomingUrls.listen(_showAddDialog);
    _browserRequests = controller.browserRequests.listen((_) {
      if (mounted) setState(() => _tab = 1);
    });
    _lifecycle = AppLifecycleListener(
      onExitRequested: () async {
        await controller.shutdown();
        return AppExitResponse.exit;
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final pending = controller.takePendingUrl();
      if (pending != null) _showAddDialog(pending);
      final error = controller.startupError;
      if (error != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Kayıtlı liste okunamadı: ${error.message}')),
        );
      }
    });
  }

  @override
  void dispose() {
    unawaited(_incoming?.cancel());
    unawaited(_browserRequests?.cancel());
    _lifecycle?.dispose();
    super.dispose();
  }

  void _showAddDialog([String? initialUrl]) {
    unawaited(
      showDialog<void>(
        context: context,
        builder: (_) => AddDownloadDialog(initialUrl: initialUrl),
      ),
    );
  }

  void _openSettings() {
    unawaited(
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => const SettingsPage())),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!mobileFeatures) return _downloads(context);
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: [_downloads(context), const BrowserPage(), const StoryPage()],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (index) => setState(() => _tab = index),
        destinations: [
          NavigationDestination(
            icon: Badge(
              isLabelVisible: _activeCount(context) > 0,
              label: Text('${_activeCount(context)}'),
              child: const Icon(Icons.download_outlined),
            ),
            selectedIcon: const Icon(Icons.download),
            label: 'İndirmeler',
          ),
          const NavigationDestination(
            icon: Icon(Icons.public),
            label: 'Tarayıcı',
          ),
          const NavigationDestination(
            icon: Icon(Icons.auto_stories_outlined),
            selectedIcon: Icon(Icons.auto_stories),
            label: 'Hikayeler',
          ),
        ],
      ),
    );
  }

  int _activeCount(BuildContext context) => context
      .watch<AppController>()
      .tasks
      .where((t) => t.state.isActive || t.state == DownloadState.queued)
      .length;

  Future<void> _clearFinished(AppController controller) async {
    final messenger = ScaffoldMessenger.of(context);
    final count = await controller.clearFinished();
    messenger.showSnackBar(
      SnackBar(content: Text('$count indirme listeden kaldırıldı')),
    );
  }

  List<DownloadTask> _visible(List<DownloadTask> tasks) {
    final query = _query.trim().toLowerCase();
    return tasks.where((t) {
      if (!_filter.matches(t)) return false;
      if (_category != null) {
        final cat = classifyDownloadCategory(
          t.current.fileName ?? t.request.fileName,
          isTorrent: t.current.isTorrent || isTorrentUri(t.request.url),
          isMedia: t.current.isMedia || t.request.media != null,
        );
        if (cat != _category) return false;
      }
      if (query.isEmpty) return true;
      final name = (t.current.fileName ?? '').toLowerCase();
      return name.contains(query) ||
          t.request.url.toString().toLowerCase().contains(query);
    }).toList();
  }

  Widget _downloads(BuildContext context) {
    final controller = context.watch<AppController>();
    final allTasks = controller.tasks;
    final tasks = _visible(allTasks);
    final hasPausable = allTasks.any(
      (t) => t.state.isActive || t.state == DownloadState.queued,
    );
    final hasResumable = allTasks.any((t) => t.state == DownloadState.paused);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 12,
        leading: const Padding(
          padding: EdgeInsets.only(left: 12),
          child: AppLogo(size: 32),
        ),
        title: _searching
            ? TextField(
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'İndirmelerde ara',
                  border: InputBorder.none,
                ),
                onChanged: (value) => setState(() => _query = value),
              )
            : const Text('NJ Downloader Manager'),
        actions: [
          IconButton(
            tooltip: _searching ? 'Aramayı kapat' : 'Ara',
            icon: Icon(_searching ? Icons.close : Icons.search),
            onPressed: () => setState(() {
              _searching = !_searching;
              if (!_searching) _query = '';
            }),
          ),
          IconButton(
            tooltip: 'Tümünü duraklat',
            icon: const Icon(Icons.pause_circle_outline),
            onPressed: hasPausable
                ? () => unawaited(controller.pauseAll())
                : null,
          ),
          IconButton(
            tooltip: 'Tümünü sürdür',
            icon: const Icon(Icons.play_circle_outline),
            onPressed: hasResumable ? controller.resumeAll : null,
          ),
          IconButton(
            tooltip: 'Ayarlar',
            icon: const Icon(Icons.settings_outlined),
            onPressed: _openSettings,
          ),
          PopupMenuButton<String>(
            tooltip: 'Diğer',
            onSelected: (value) {
              if (value == 'clear') unawaited(_clearFinished(controller));
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'clear',
                enabled: allTasks.any((t) => t.state.isTerminal),
                child: const Text('Bitenleri listeden temizle'),
              ),
            ],
          ),
          const SizedBox(width: 4),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddDialog,
        icon: const Icon(Icons.add),
        label: const Text('İndirme ekle'),
      ),
      body: Column(
        children: [
          if (controller.foregroundBlocked && Platform.isAndroid)
            const _Banner(
              text:
                  'Sistem arka plan servisine izin vermedi. '
                  'Uygulamadan çıkarsanız indirmeler durabilir.',
            ),
          if (controller.publishError != null)
            _Banner(
              text: controller.publishError!,
              action: TextButton(
                onPressed: controller.clearPublishError,
                child: const Text('Kapat'),
              ),
            ),
          if (controller.captureError != null)
            _Banner(
              text:
                  'Tarayıcı bağlantısı başlatılamadı. '
                  'Ayarlardan başka bir port deneyin.',
              action: TextButton(
                onPressed: _openSettings,
                child: const Text('Ayarlar'),
              ),
            ),
          if (allTasks.isNotEmpty)
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final filter in DownloadFilter.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        label: Text(
                          filter == DownloadFilter.all
                              ? filter.label
                              : '${filter.label} '
                                    '(${allTasks.where(filter.matches).length})',
                        ),
                        selected: _filter == filter,
                        onSelected: (_) => setState(() => _filter = filter),
                      ),
                    ),
                  for (final category in DownloadCategory.values)
                    if (allTasks.any(
                      (t) =>
                          classifyDownloadCategory(
                            t.current.fileName ?? t.request.fileName,
                            isTorrent:
                                t.current.isTorrent ||
                                isTorrentUri(t.request.url),
                            isMedia:
                                t.current.isMedia || t.request.media != null,
                          ) ==
                          category,
                    ))
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: FilterChip(
                          label: Text(category.label),
                          selected: _category == category,
                          onSelected: (_) => setState(
                            () => _category = _category == category
                                ? null
                                : category,
                          ),
                        ),
                      ),
                ],
              ),
            ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= wideLayoutBreakpoint;
                if (allTasks.isNotEmpty && tasks.isEmpty) {
                  return const Center(
                    child: Text('Bu süzgece uyan indirme yok'),
                  );
                }
                return wide ? _wide(tasks) : _list(tasks, wide: false);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _wide(List<DownloadTask> tasks) {
    final selected = tasks.where((t) => t.id == _selectedId).firstOrNull;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(flex: 3, child: _list(tasks, wide: true)),
        const VerticalDivider(width: 1),
        SizedBox(
          width: 360,
          child: selected == null
              ? const _DetailPlaceholder()
              : DownloadDetail(key: ValueKey(selected.id), task: selected),
        ),
      ],
    );
  }

  Widget _list(List<DownloadTask> tasks, {required bool wide}) {
    if (tasks.isEmpty) return const _EmptyState();
    return ListView.separated(
      padding: const EdgeInsets.only(top: 8, bottom: 96),
      itemCount: tasks.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final task = tasks[index];
        return DownloadTile(
          key: ValueKey(task.id),
          task: task,
          selected: wide && task.id == _selectedId,
          onTap: () {
            if (wide) {
              setState(() => _selectedId = task.id);
            } else {
              unawaited(
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => _DetailRoute(task: task),
                  ),
                ),
              );
            }
          },
        );
      },
    );
  }
}

/// Mobil ayrıntı sayfası; görev listeden kaldırılınca kendini kapatır.
class _DetailRoute extends StatelessWidget {
  const _DetailRoute({required this.task});

  final DownloadTask task;

  @override
  Widget build(BuildContext context) {
    final exists = context.watch<AppController>().tasks.contains(task);
    if (!exists) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) Navigator.of(context).maybePop();
      });
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Ayrıntılar')),
      body: exists ? DownloadDetail(task: task) : const SizedBox.shrink(),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.text, this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.errorContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                text,
                style: TextStyle(color: colors.onErrorContainer),
              ),
            ),
            ?action,
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const AppLogo(size: 72),
            const SizedBox(height: 16),
            Text('Henüz indirme yok', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Başlamak için bir bağlantı ekleyin.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailPlaceholder extends StatelessWidget {
  const _DetailPlaceholder();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Text(
        'Ayrıntılar için bir indirme seçin',
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
