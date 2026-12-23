import 'dart:async';
import 'dart:typed_data';

import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_camera/core/camera_model.dart';
import 'package:suite_camera/core/types.dart';

/// Shutter, thumbnail, camera switch and the photo/video choice.
class ShutterControls extends StatelessWidget {
  const new({
    required this.model,
    required this.vertical,
    required this.onOpenViewer,
    super.key,
  });

  final CameraModel model;
  final bool vertical;
  final VoidCallback onOpenViewer;

  /// Both neighbours of the shutter take the same room whatever they show, so
  /// it stays in the middle and does not move under the thumb.
  Widget _side(Widget button) =>
      SizedBox.square(dimension: 64, child: Center(child: button));

  Widget _mode(CaptureMode mode, String label) => TextButton(
    onPressed: model.recording ? null : () => unawaited(model.setMode(mode)),
    style: TextButton.styleFrom(
      foregroundColor: model.mode == mode ? AppPalette.accent : Colors.white,
    ),
    child: Text(label),
  );

  Widget _thumbnail() {
    if (model.recording) {
      return IconButton(
        iconSize: AppSpacing.xl,
        color: Colors.white,
        tooltip: model.pausedRecording ? 'Resume' : 'Pause',
        icon: Icon(model.pausedRecording ? Icons.play_arrow : Icons.pause),
        onPressed: model.togglePause,
      );
    }
    final latest = model.latest;
    if (model.forResult) {
      return IconButton(
        color: Colors.white,
        tooltip: 'Cancel',
        icon: const Icon(Icons.close),
        onPressed: () => unawaited(model.cancelCapture()),
      );
    }
    if (latest == null) return const SizedBox();
    return IconButton(
      tooltip: 'Last shot',
      onPressed: onOpenViewer,
      icon: _Thumbnail(
        key: ValueKey(latest.uri),
        load: () => model.device.loadImage(latest.uri, 160),
      ),
    );
  }

  Widget _shutter() {
    final video = model.mode == CaptureMode.video;
    return IconButton(
      tooltip: !video
          ? 'Take photo'
          : model.recording
          ? 'Stop recording'
          : 'Start recording',
      iconSize: 72,
      color: video ? AppPalette.danger : Colors.white,
      disabledColor: Colors.white38,
      onPressed: model.info == null ? null : () => unawaited(model.shutter()),
      icon: model.busy && !video
          ? const SizedBox.square(
              dimension: 72,
              child: CircularProgressIndicator(),
            )
          : Icon(
              model.recording
                  ? Icons.stop_circle
                  : video
                  ? Icons.fiber_manual_record
                  : Icons.circle,
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final switcher = model.info?.canSwitch ?? false
        ? IconButton(
            iconSize: AppSpacing.xl,
            color: Colors.white,
            tooltip: 'Switch camera',
            icon: const Icon(Icons.cameraswitch),
            onPressed: model.recording
                ? null
                : () => unawaited(model.switchFacing()),
          )
        : const SizedBox();
    final modes = [
      _mode(CaptureMode.photo, 'Photo'),
      _mode(CaptureMode.video, 'Video'),
    ];
    if (vertical) {
      return SizedBox(
        width: 112,
        child: Center(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _side(switcher),
                _shutter(),
                _side(_thumbnail()),
                for (final mode in modes)
                  FittedBox(fit: BoxFit.scaleDown, child: mode),
              ],
            ),
          ),
        ),
      );
    }
    return Column(
      children: [
        Wrap(alignment: WrapAlignment.center, children: modes),
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [_side(_thumbnail()), _shutter(), _side(switcher)],
          ),
        ),
      ],
    );
  }
}

class _Thumbnail extends StatefulWidget {
  const new({required this.load, super.key});

  final Future<Uint8List?> Function() load;

  @override
  State<_Thumbnail> createState() => _ThumbnailState();
}

class _ThumbnailState extends State<_Thumbnail> {
  late final Future<Uint8List?> _bytes = widget.load();

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _bytes,
    builder: (context, snapshot) => ClipOval(
      child: SizedBox.square(
        dimension: 48,
        child: snapshot.data == null
            ? const ColoredBox(color: Colors.white24)
            : Image.memory(snapshot.data!, fit: BoxFit.cover),
      ),
    ),
  );
}
