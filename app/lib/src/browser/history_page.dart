import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_controller.dart';
import 'browser_store.dart';

/// Geçmiş veya kaydedilenler listesi. Bir öğeye dokunulunca adresi döndürür.
class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key, required this.bookmarks});

  final bool bookmarks;

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  String _query = '';

  Future<void> _clear(BrowserStore store) async {
    if (widget.bookmarks) {
      final ok = await _confirm('Tüm kaydedilenler silinsin mi?');
      if (ok) store.clearBookmarks();
      return;
    }
    final since = await showDialog<DateTime?>(
      context: context,
      builder: (dialogContext) {
        final now = DateTime.now();
        void pick(DateTime? value) => Navigator.pop(dialogContext, value);
        return SimpleDialog(
          title: const Text('Geçmişi temizle'),
          children: [
            SimpleDialogOption(
              onPressed: () => pick(now.subtract(const Duration(hours: 1))),
              child: const Text('Son 1 saat'),
            ),
            SimpleDialogOption(
              onPressed: () => pick(DateTime(now.year, now.month, now.day)),
              child: const Text('Bugün'),
            ),
            SimpleDialogOption(
              onPressed: () => pick(now.subtract(const Duration(days: 7))),
              child: const Text('Son 7 gün'),
            ),
            SimpleDialogOption(
              onPressed: () => pick(DateTime.fromMillisecondsSinceEpoch(0)),
              child: const Text('Tümü'),
            ),
          ],
        );
      },
    );
    if (since == null) return;
    store.clearHistory(since: since.millisecondsSinceEpoch == 0 ? null : since);
  }

  Future<bool> _confirm(String text) async {
    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(text),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Vazgeç'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Sil'),
              ),
            ],
          ),
        ) ??
        false;
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<BrowserStore>();
    final saveHistory = context.select<AppController, bool>(
      (c) => c.settings.saveHistory,
    );
    final all = widget.bookmarks ? store.bookmarks : store.history;
    final query = _query.toLowerCase();
    final entries = query.isEmpty
        ? all
        : all
              .where(
                (e) =>
                    e.title.toLowerCase().contains(query) ||
                    e.url.toLowerCase().contains(query),
              )
              .toList();
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.bookmarks ? 'Kaydedilenler' : 'Geçmiş'),
        actions: [
          IconButton(
            tooltip: 'Temizle',
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: all.isEmpty ? null : () => unawaited(_clear(store)),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              decoration: const InputDecoration(
                isDense: true,
                prefixIcon: Icon(Icons.search),
                hintText: 'Ara',
                border: OutlineInputBorder(),
              ),
              onChanged: (value) => setState(() => _query = value),
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          if (!widget.bookmarks && !saveHistory)
            ListTile(
              leading: const Icon(Icons.info_outline),
              title: const Text('Geçmiş kaydı kapalı'),
              subtitle: const Text('Ayarlar › Gizlilik bölümünden açılabilir.'),
              tileColor: theme.colorScheme.surfaceContainerHighest,
            ),
          Expanded(
            child: entries.isEmpty
                ? Center(
                    child: Text(
                      widget.bookmarks ? 'Kaydedilen sayfa yok' : 'Geçmiş boş',
                      style: theme.textTheme.bodyMedium,
                    ),
                  )
                : ListView.builder(
                    itemCount: entries.length,
                    itemBuilder: (context, index) {
                      final entry = entries[index];
                      final header =
                          !widget.bookmarks &&
                          (index == 0 ||
                              !_sameDay(entries[index - 1].time, entry.time));
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (header)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                              child: Text(
                                _dayLabel(entry.time),
                                style: theme.textTheme.labelLarge?.copyWith(
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                            ),
                          Dismissible(
                            key: ValueKey(
                              '${entry.url}-${entry.time.millisecondsSinceEpoch}',
                            ),
                            direction: DismissDirection.endToStart,
                            background: ColoredBox(
                              color: theme.colorScheme.errorContainer,
                              child: const Align(
                                alignment: AlignmentDirectional.centerEnd,
                                child: Padding(
                                  padding: EdgeInsets.all(16),
                                  child: Icon(Icons.delete_outline),
                                ),
                              ),
                            ),
                            onDismissed: (_) => widget.bookmarks
                                ? store.removeBookmark(entry)
                                : store.removeHistory(entry),
                            child: ListTile(
                              leading: Icon(
                                widget.bookmarks
                                    ? Icons.bookmark_outline
                                    : Icons.public,
                              ),
                              title: Text(
                                entry.displayTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                entry.url,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: widget.bookmarks
                                  ? null
                                  : Text(_time(entry.time)),
                              onTap: () => Navigator.pop(context, entry.url),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static String _two(int value) => value.toString().padLeft(2, '0');

  static String _time(DateTime t) => '${_two(t.hour)}:${_two(t.minute)}';

  static String _dayLabel(DateTime t) {
    final now = DateTime.now();
    if (_sameDay(t, now)) return 'Bugün';
    if (_sameDay(t, now.subtract(const Duration(days: 1)))) return 'Dün';
    return '${_two(t.day)}.${_two(t.month)}.${t.year}';
  }
}
