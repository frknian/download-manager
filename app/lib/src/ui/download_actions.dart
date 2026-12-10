import 'dart:async';
import 'dart:io';

import 'package:dm_core/dm_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../app_controller.dart';
import 'player_page.dart';

/// Duruma uygun duraklat, devam, iptal ve kaldır düğmeleri.
class DownloadActions extends StatelessWidget {
  const DownloadActions({super.key, required this.task, this.compact = false});

  final DownloadTask task;

  /// Dar listede kaldırma düğmesi menüye alınır.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final controller = context.read<AppController>();
    final state = task.state;
    final canPause = state.isActive || state == DownloadState.queued;
    final canResume =
        state == DownloadState.paused || state == DownloadState.failed;
    final canCancel = canPause || canResume;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (canPause)
          IconButton(
            tooltip: task.current.resumable
                ? 'Duraklat'
                : 'Duraklat (sunucu devamı desteklemiyor, baştan başlar)',
            icon: const Icon(Icons.pause),
            onPressed: () => unawaited(controller.pause(task)),
          ),
        if (canResume)
          IconButton(
            tooltip: state == DownloadState.failed
                ? 'Yeniden dene'
                : 'Devam et',
            icon: Icon(
              state == DownloadState.failed ? Icons.refresh : Icons.play_arrow,
            ),
            onPressed: () => controller.resume(task),
          ),
        if (canCancel)
          IconButton(
            tooltip: 'İptal et',
            icon: const Icon(Icons.close),
            onPressed: () => unawaited(controller.cancel(task)),
          ),
        if (state.isTerminal && !compact)
          IconButton(
            tooltip: 'Listeden kaldır',
            icon: const Icon(Icons.delete_outline),
            onPressed: () => unawaited(_confirmRemove(context, controller)),
          ),
        PopupMenuButton<_Action>(
          tooltip: 'Diğer işlemler',
          onSelected: (action) => unawaited(_run(context, controller, action)),
          itemBuilder: (_) => [
            if (controller.isPlayable(task))
              const PopupMenuItem(
                value: _Action.play,
                child: ListTile(
                  leading: Icon(Icons.play_circle_outline),
                  title: Text('Oynat'),
                ),
              ),
            if (controller.hasLocalFile(task))
              const PopupMenuItem(
                value: _Action.open,
                child: ListTile(
                  leading: Icon(Icons.open_in_new),
                  title: Text('Başka uygulamada aç'),
                ),
              ),
            if (Platform.isAndroid)
              const PopupMenuItem(
                value: _Action.share,
                child: ListTile(
                  leading: Icon(Icons.share_outlined),
                  title: Text('Paylaş'),
                ),
              ),
            const PopupMenuItem(
              value: _Action.copy,
              child: ListTile(
                leading: Icon(Icons.link),
                title: Text('Adresi kopyala'),
              ),
            ),
            const PopupMenuItem(
              value: _Action.delete,
              child: ListTile(
                leading: Icon(Icons.delete_outline),
                title: Text('Sil'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _run(
    BuildContext context,
    AppController controller,
    _Action action,
  ) async {
    switch (action) {
      case _Action.play:
        await openPlayer(context, task);
      case _Action.open:
        await controller.openDownload(task);
      case _Action.share:
        await controller.shareDownload(task);
      case _Action.copy:
        await Clipboard.setData(
          ClipboardData(text: task.request.url.toString()),
        );
      case _Action.delete:
        await confirmDelete(context, controller, task);
    }
  }

  Future<void> _confirmRemove(
    BuildContext context,
    AppController controller,
  ) async {
    // Android'de dosya İndirilenler'e taşındıysa burada silinecek bir şey yoktur;
    // herkese açık kopya kullanıcınındır ve seçenek olarak sunulmaz.
    final path = task.current.filePath;
    final fileExists =
        path != null &&
        FileSystemEntity.typeSync(path) != FileSystemEntityType.notFound;
    if (task.state != DownloadState.completed || !fileExists) {
      await controller.remove(task);
      return;
    }
    final deleteFile = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Listeden kaldırılsın mı?'),
        content: Text(task.current.fileName ?? task.request.url.toString()),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Vazgeç'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Dosyayı da sil'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Yalnızca kaldır'),
          ),
        ],
      ),
    );
    if (deleteFile == null) return;
    try {
      await controller.remove(task, deleteFile: deleteFile);
    } on DownloadException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }
}

enum _Action { play, open, share, copy, delete }

/// Yerleşik oynatıcıyı açar.
Future<void> openPlayer(BuildContext context, DownloadTask task) =>
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => PlayerPage(task: task)));

/// Her durumdaki indirmeyi siler; sürüyorsa iptal edilir. Dosya varsa silinip
/// silinmeyeceği sorulur.
Future<void> confirmDelete(
  BuildContext context,
  AppController controller,
  DownloadTask task,
) async {
  final hasFile = controller.hasLocalFile(task);
  var deleteFile = false;
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setState) => AlertDialog(
        title: const Text('İndirme silinsin mi?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(task.current.fileName ?? task.request.url.toString()),
            if (!task.state.isTerminal)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('İndirme durdurulur ve yarım dosya silinir.'),
              ),
            if (hasFile)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: deleteFile,
                title: const Text('Dosyayı cihazdan da sil'),
                onChanged: (value) =>
                    setState(() => deleteFile = value ?? false),
              ),
          ],
        ),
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
    ),
  );
  if (ok != true) return;
  try {
    await controller.deleteDownload(task, deleteFile: deleteFile);
  } on DownloadException catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }
}
