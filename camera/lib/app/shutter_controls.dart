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

  Widget _thumbnail() {
    if (model.recording) {
      return IconButton(
        tooltip: model.pausedRecording ? 'Resume' : 'Pause',
        icon: Icon(model.pausedRecording ? Icons.play_arrow : Icons.pause),
        onPressed: model.togglePause,
      );
    }
    final latest = model.latest;
    if (model.forResult) {
      return IconButton(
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
    // one-look: the big shutter button
    return IconButton(
      tooltip: !video
          ? 'Take photo'
          : model.recording
          ? 'Stop recording'
          : 'Start recording',
      style: AppButton.tinted(
        video ? AppButtonTone.danger : AppButtonTone.onImage,
      ).merge(AppButton.big),
      onPressed: model.info == null ? null : () => unawaited(model.shutter()),
      icon: model.busy && !video
          ? const SizedBox.square(
              dimension: AppSpacing.xl,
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
            tooltip: 'Switch camera',
            icon: const Icon(Icons.cameraswitch),
            onPressed: model.recording
                ? null
                : () => unawaited(model.switchFacing()),
          )
        : const SizedBox();
    final modes = SegmentedButton<CaptureMode>(
      showSelectedIcon: false,
      direction: vertical ? Axis.vertical : Axis.horizontal,
      segments: const [
        ButtonSegment(value: CaptureMode.photo, label: Text('Photo')),
        ButtonSegment(value: CaptureMode.video, label: Text('Video')),
      ],
      selected: {model.mode},
      onSelectionChanged: model.recording
          ? null
          : (picked) => unawaited(model.setMode(picked.single)),
    );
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
                FittedBox(fit: BoxFit.scaleDown, child: modes),
              ],
            ),
          ),
        ),
      );
    }
    return Column(
      children: [
        modes,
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
    // 32 px and the room around it make a button of 48 px, like every other.
    builder: (context, snapshot) => ClipOval(
      child: SizedBox.square(
        dimension: AppSpacing.xl,
        child: snapshot.data == null
            ? const ColoredBox(color: Colors.white24)
            : Image.memory(snapshot.data!, fit: BoxFit.cover),
      ),
    ),
  );
}
