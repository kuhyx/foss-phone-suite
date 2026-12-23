import 'dart:typed_data';
import 'dart:ui';

import 'package:suite_camera/core/preview_geometry.dart';
import 'package:suite_camera/core/types.dart';

sealed class DeviceEvent {
  const new();
}

class PreviewChanged extends DeviceEvent {
  const new(this.geometry);
  final PreviewGeometry geometry;
}

class QrSeen extends DeviceEvent {
  const new(this.text);
  final String text;
}

/// A volume or camera key was pressed.
class ShutterKey extends DeviceEvent {
  const new();
}

class RecordingProgress extends DeviceEvent {
  const new(this.elapsed, {required this.paused});
  final Duration elapsed;
  final bool paused;
}

/// The recording ended; [item] is null when nothing was saved.
class RecordingFinished extends DeviceEvent {
  const new({this.item, this.problem});
  final MediaItem? item;
  final RecordingProblem? problem;
}

enum RecordingProblem { storageFull, interrupted, failed }

/// The camera stopped or came back ([problem] null).
class CameraStateChanged extends DeviceEvent {
  const new(this.problem);
  final CameraProblem? problem;
}

enum CameraProblem { inUse, disabled, failed }

/// The app was opened again with another purpose.
class Relaunched extends DeviceEvent {
  const new(this.kind);
  final LaunchKind kind;
}

/// Everything the app asks Android for.
abstract class CameraDevice {
  Stream<DeviceEvent> get events;

  Future<LaunchKind> launchKind();

  Future<bool> granted(AppPermission permission);
  Future<bool> request(AppPermission permission);
  Future<void> openAppSettings();

  Future<String?> loadSettings();
  Future<void> saveSettings(String json);

  /// Throws [NoCameraException] when the phone has no usable camera.
  Future<CameraInfo> bind(BindConfig config);
  Future<void> setZoom(double ratio);
  Future<void> setExposure(int index);

  /// [point] is in buffer coordinates, 0..1.
  Future<void> focus(Offset point);
  Future<void> setTorch({required bool on});
  Future<void> setFlash(FlashMode mode);
  Future<void> setShutterKeys({required bool enabled});
  Future<void> setLocation({required bool enabled});

  Future<int> freeBytes();

  /// [review] keeps the file private until another app has accepted it.
  Future<MediaItem> takePhoto(String name, {required bool review});
  Future<void> startRecording(
    String name, {
    required bool review,
    required bool audio,
  });
  Future<void> pauseRecording();
  Future<void> resumeRecording();
  Future<void> stopRecording();

  /// Newest first; only what this app may read.
  Future<List<MediaItem>> listMedia();
  Future<Uint8List?> loadImage(String uri, int maxSide);
  Future<MediaDetails?> details(String uri);
  Future<void> share(MediaItem item);

  /// Asks Android's own confirmation; false when the user kept the file.
  Future<bool> delete(String uri);
  Future<bool> openLink(String link);

  /// Answers the app that asked for a picture; null means cancelled.
  Future<void> finishCapture(MediaItem? item);
  Future<void> discard(String uri);
}

class NoCameraException implements Exception {
  const new();
}
