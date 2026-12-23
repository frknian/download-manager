import 'dart:async';
import 'dart:io';

import 'package:dm_core/dm_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';

import '../app_controller.dart';

/// İndirilen video/sesi veya izinli bir ağ medya önizlemesini uygulama içinde oynatır.
class PlayerPage extends StatefulWidget {
  const PlayerPage({super.key, required DownloadTask this.task})
    : previewUrl = null,
      previewTitle = null;

  const PlayerPage.preview({
    super.key,
    required Uri url,
    String? title,
  }) : task = null,
       previewUrl = url,
       previewTitle = title;

  final DownloadTask? task;
  final Uri? previewUrl;
  final String? previewTitle;

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> {
  VideoPlayerController? _video;
  String? _error;
  bool _controlsVisible = true;
  bool _fullscreen = false;
  bool _loop = false;
  Timer? _hideTimer;

  static const _speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  Future<void> _open() async {
    final app = context.read<AppController>();
    final task = widget.task;
    final preview = widget.previewUrl;
    final VideoPlayerController video;
    if (preview != null) {
      if (!(preview.isScheme('http') || preview.isScheme('https'))) {
        setState(() => _error = 'Yalnızca http/https önizlemeleri desteklenir.');
        return;
      }
      video = VideoPlayerController.networkUrl(preview);
    } else if (task != null) {
      final contentUri = app.contentUriOf(task);
      final path = task.current.filePath;
      if (contentUri != null && Platform.isAndroid) {
        video = VideoPlayerController.contentUri(Uri.parse(contentUri));
      } else if (path != null && File(path).existsSync()) {
        video = VideoPlayerController.file(File(path));
      } else {
        setState(
          () => _error = 'Dosya bulunamadı; taşınmış veya silinmiş olabilir.',
        );
        return;
      }
    } else {
      setState(() => _error = 'Oynatılacak medya bulunamadı.');
      return;
    }
    try {
      await video.initialize();
    } on PlatformException catch (e) {
      await video.dispose();
      if (mounted) {
        setState(() => _error = 'Oynatılamadı: ${e.message ?? e.code}');
      }
      return;
    }
    if (!mounted) {
      await video.dispose();
      return;
    }
    video.addListener(_onTick);
    setState(() => _video = video);
    await video.play();
    _scheduleHide();
  }

  void _onTick() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _video?.removeListener(_onTick);
    unawaited(_video?.dispose());
    if (_fullscreen) unawaited(_restoreSystemUi());
    super.dispose();
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && (_video?.value.isPlaying ?? false)) {
        setState(() => _controlsVisible = false);
      }
    });
  }

  void _toggleControls() {
    setState(() => _controlsVisible = !_controlsVisible);
    if (_controlsVisible) _scheduleHide();
  }

  Future<void> _togglePlay() async {
    final video = _video;
    if (video == null) return;
    if (video.value.isPlaying) {
      await video.pause();
    } else {
      if (video.value.position >= video.value.duration) {
        await video.seekTo(Duration.zero);
      }
      await video.play();
      _scheduleHide();
    }
  }

  Future<void> _seekBy(Duration offset) async {
    final video = _video;
    if (video == null) return;
    var target = video.value.position + offset;
    if (target < Duration.zero) target = Duration.zero;
    if (target > video.value.duration) target = video.value.duration;
    await video.seekTo(target);
    _scheduleHide();
  }

  Future<void> _toggleFullscreen() async {
    _fullscreen = !_fullscreen;
    if (_fullscreen) {
      final size = _video?.value.size;
      final landscape = size == null || size.width >= size.height;
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      if (landscape) {
        await SystemChrome.setPreferredOrientations([
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]);
      }
    } else {
      await _restoreSystemUi();
    }
    if (mounted) setState(() {});
  }

  Future<void> _restoreSystemUi() async {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    await SystemChrome.setPreferredOrientations(const []);
  }

  static String _clock(Duration d) {
    String two(int v) => v.toString().padLeft(2, '0');
    final h = d.inHours;
    final m = two(d.inMinutes % 60);
    final s = two(d.inSeconds % 60);
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final task = widget.task;
    final name =
        widget.previewTitle ??
        task?.current.fileName ??
        widget.previewUrl?.pathSegments.where((s) => s.isNotEmpty).lastOrNull ??
        'Oynatıcı';
    final video = _video;
    final isAudio =
        AppController.mimeTypeOf(name)?.startsWith('audio/') ??
        (widget.previewUrl?.path.toLowerCase().endsWith('.mp3') ?? false);
    return PopScope(
      canPop: !_fullscreen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_toggleFullscreen());
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: _fullscreen
            ? null
            : AppBar(
                backgroundColor: Colors.black,
                foregroundColor: Colors.white,
                title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
                actions: [
                  IconButton(
                    tooltip: 'Paylaş',
                    icon: const Icon(Icons.share_outlined),
                    onPressed: () {
                      final app = context.read<AppController>();
                      if (task != null) {
                        unawaited(app.shareDownload(task));
                      } else if (widget.previewUrl != null) {
                        unawaited(
                          app.bridge.shareText(
                            widget.previewUrl.toString(),
                            subject: name,
                          ),
                        );
                      }
                    },
                  ),
                  if (task != null)
                    IconButton(
                      tooltip: 'Başka uygulamada aç',
                      icon: const Icon(Icons.open_in_new),
                      onPressed: () => unawaited(
                        context.read<AppController>().openDownload(task),
                      ),
                    ),
                ],
              ),
        body: _error != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    _error!,
                    style: const TextStyle(color: Colors.white),
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            : video == null
            ? const Center(child: CircularProgressIndicator())
            : GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _toggleControls,
                onDoubleTapDown: (details) {
                  final width = MediaQuery.sizeOf(context).width;
                  unawaited(
                    _seekBy(
                      details.localPosition.dx < width / 2
                          ? const Duration(seconds: -10)
                          : const Duration(seconds: 10),
                    ),
                  );
                },
                onDoubleTap: () {},
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Center(
                      child: isAudio
                          ? const Icon(
                              Icons.audiotrack,
                              size: 120,
                              color: Colors.white24,
                            )
                          : AspectRatio(
                              aspectRatio: video.value.aspectRatio,
                              child: VideoPlayer(video),
                            ),
                    ),
                    if (video.value.isBuffering)
                      const Center(child: CircularProgressIndicator()),
                    AnimatedOpacity(
                      opacity: _controlsVisible ? 1 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: IgnorePointer(
                        ignoring: !_controlsVisible,
                        child: _controls(video),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _controls(VideoPlayerController video) {
    final value = video.value;
    final duration = value.duration;
    final position = value.position > duration ? duration : value.position;
    const white = Colors.white;
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Colors.black54],
          stops: [0.6, 1],
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: '10 sn geri',
                iconSize: 36,
                color: white,
                icon: const Icon(Icons.replay_10),
                onPressed: () =>
                    unawaited(_seekBy(const Duration(seconds: -10))),
              ),
              const SizedBox(width: 24),
              IconButton.filled(
                tooltip: value.isPlaying ? 'Duraklat' : 'Oynat',
                iconSize: 48,
                icon: Icon(value.isPlaying ? Icons.pause : Icons.play_arrow),
                onPressed: () => unawaited(_togglePlay()),
              ),
              const SizedBox(width: 24),
              IconButton(
                tooltip: '10 sn ileri',
                iconSize: 36,
                color: white,
                icon: const Icon(Icons.forward_10),
                onPressed: () =>
                    unawaited(_seekBy(const Duration(seconds: 10))),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Text(_clock(position), style: const TextStyle(color: white)),
                  Expanded(
                    child: Slider(
                      value: position.inMilliseconds.toDouble(),
                      max: duration.inMilliseconds.clamp(1, 1 << 40).toDouble(),
                      onChanged: (ms) {
                        unawaited(
                          video.seekTo(Duration(milliseconds: ms.round())),
                        );
                        _scheduleHide();
                      },
                    ),
                  ),
                  Text(_clock(duration), style: const TextStyle(color: white)),
                  PopupMenuButton<double>(
                    tooltip: 'Oynatma hızı',
                    initialValue: value.playbackSpeed,
                    onSelected: (speed) =>
                        unawaited(video.setPlaybackSpeed(speed)),
                    itemBuilder: (_) => [
                      for (final speed in _speeds)
                        PopupMenuItem(value: speed, child: Text('${speed}x')),
                    ],
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Text(
                        '${value.playbackSpeed}x',
                        style: const TextStyle(color: white),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: _loop ? 'Tekrarı kapat' : 'Tekrarla',
                    color: _loop
                        ? Theme.of(context).colorScheme.primary
                        : white,
                    icon: const Icon(Icons.repeat),
                    onPressed: () {
                      setState(() => _loop = !_loop);
                      unawaited(video.setLooping(_loop));
                    },
                  ),
                  IconButton(
                    tooltip: _fullscreen ? 'Tam ekrandan çık' : 'Tam ekran',
                    color: white,
                    icon: Icon(
                      _fullscreen ? Icons.fullscreen_exit : Icons.fullscreen,
                    ),
                    onPressed: () => unawaited(_toggleFullscreen()),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
