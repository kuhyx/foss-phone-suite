import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_camera/app/format.dart';
import 'package:suite_camera/core/device.dart';
import 'package:suite_camera/core/types.dart';
import 'package:video_player/video_player.dart';

/// One photo, zoomable, or one video with a play button.
class MediaView extends StatelessWidget {
  const new({
    required this.device,
    required this.item,
    this.onZoomed,
    super.key,
  });

  final CameraDevice device;
  final MediaItem item;

  /// Told while a photo is zoomed, so swiping pans instead of paging.
  final ValueChanged<bool>? onZoomed;

  @override
  Widget build(BuildContext context) => item.isVideo
      ? _Video(item: item)
      : _Photo(device: device, item: item, onZoomed: onZoomed);
}

class _Photo extends StatefulWidget {
  const new({required this.device, required this.item, this.onZoomed});

  final CameraDevice device;
  final MediaItem item;
  final ValueChanged<bool>? onZoomed;

  @override
  State<_Photo> createState() => _PhotoState();
}

class _PhotoState extends State<_Photo> {
  late final Future<Uint8List?> _bytes = widget.device.loadImage(
    widget.item.uri,
    4096,
  );
  final _transform = TransformationController();
  bool _zoomed = false;

  @override
  void initState() {
    super.initState();
    // Not at the end of the gesture: a quick pinch glides on after it.
    _transform.addListener(_tellZoomed);
  }

  void _tellZoomed() {
    final zoomed = _transform.value.getMaxScaleOnAxis() > 1.01;
    if (zoomed == _zoomed) return;
    _zoomed = zoomed;
    widget.onZoomed?.call(zoomed);
  }

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _bytes,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      final bytes = snapshot.data;
      if (bytes == null) {
        return const EmptyState(
          icon: Icons.broken_image,
          title: 'Cannot show this file',
          message: 'It may have been moved or deleted.',
        );
      }
      return InteractiveViewer(
        transformationController: _transform,
        maxScale: 8,
        child: Center(
          child: Image.memory(bytes, semanticLabel: widget.item.name),
        ),
      );
    },
  );
}

class _Video extends StatefulWidget {
  const new({required this.item});

  final MediaItem item;

  @override
  State<_Video> createState() => _VideoState();
}

class _VideoState extends State<_Video> {
  late final VideoPlayerController _player;
  bool _ready = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    final uri = Uri.parse(widget.item.uri);
    _player = uri.scheme == 'file'
        ? VideoPlayerController.file(File(uri.toFilePath()))
        : VideoPlayerController.contentUri(uri);
    unawaited(_open());
  }

  Future<void> _open() async {
    try {
      await _player.initialize();
      _ready = true;
    } on Object {
      _failed = true;
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    unawaited(_player.dispose());
    super.dispose();
  }

  Future<void> _toggle() =>
      _player.value.isPlaying ? _player.pause() : _player.play();

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return const EmptyState(
        icon: Icons.videocam_off,
        title: 'Cannot play this video',
        message: 'It may have been moved or deleted.',
      );
    }
    if (!_ready) return const Center(child: CircularProgressIndicator());
    return ValueListenableBuilder(
      valueListenable: _player,
      builder: (context, value, _) => Column(
        children: [
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: value.aspectRatio,
                child: VideoPlayer(_player),
              ),
            ),
          ),
          VideoProgressIndicator(
            _player,
            allowScrubbing: true,
            // The bar itself is too thin for a finger.
            padding: const EdgeInsets.symmetric(vertical: 22),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                iconSize: AppSpacing.xl,
                tooltip: value.isPlaying ? 'Pause' : 'Play',
                icon: Icon(value.isPlaying ? Icons.pause : Icons.play_arrow),
                onPressed: () => unawaited(_toggle()),
              ),
              Flexible(
                child: Text(
                  '${clock(value.position)} / ${clock(value.duration)}',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
