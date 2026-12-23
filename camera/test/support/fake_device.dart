import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:suite_camera/core/device.dart';
import 'package:suite_camera/core/preview_geometry.dart';
import 'package:suite_camera/core/types.dart';

/// A 1x1 PNG, enough for Image.memory.
final Uint8List pixel = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwAD'
  'hgGAWjR9awAAAABJRU5ErkJggg==',
);

const photo = MediaItem(uri: 'content://1', name: 'IMG_1.jpg', isVideo: false);
const clip = MediaItem(uri: 'content://2', name: 'VID_2.mp4', isVideo: true);

const portrait = PreviewGeometry(
  buffer: Size(400, 300),
  crop: Size(400, 300),
  rotation: 90,
  displayRotation: 0,
  surfaceRotates: false,
  front: false,
);

class FakeDevice implements CameraDevice {
  final _events = StreamController<DeviceEvent>.broadcast(sync: true);

  /// Every call that changes something, in order.
  final calls = <String>[];
  final binds = <BindConfig>[];

  LaunchKind launch = LaunchKind.normal;
  final allowed = <AppPermission>{AppPermission.camera};

  /// What a permission dialog will answer.
  final answers = <AppPermission, bool>{};
  String? settings;
  CameraInfo info = const CameraInfo(
    textureId: 7,
    minZoom: 0.6,
    maxZoom: 8,
    hasFlash: true,
    minExposure: -6,
    maxExposure: 6,
    exposureStep: 1 / 3,
    canSwitch: true,
    qualities: [VideoQuality.uhd, VideoQuality.fhd, VideoQuality.hd],
    frameRates: [30, 60],
    effects: [PhotoEffect.night],
  );
  Object? bindError;
  Object? shotError;
  Object? recordError;
  Completer<void>? shotGate;

  /// Holds the answer of [listMedia] back.
  Completer<void>? listGate;
  int free = 1 << 40;
  List<MediaItem> media = [];
  MediaDetails? mediaDetails = MediaDetails(
    width: 4000,
    height: 3000,
    bytes: 2500000,
    takenAt: DateTime(2026, 12, 23, 9, 5),
  );
  bool deletes = true;
  bool opens = true;

  /// Image files cannot be decoded.
  bool unreadable = false;

  void _failWith(Object? error) {
    if (error != null) Error.throwWithStackTrace(error, StackTrace.current);
  }

  void send(DeviceEvent event) => _events.add(event);

  @override
  Stream<DeviceEvent> get events => _events.stream;

  @override
  Future<LaunchKind> launchKind() async => launch;

  @override
  Future<bool> granted(AppPermission permission) async =>
      allowed.contains(permission);

  @override
  Future<bool> request(AppPermission permission) async {
    calls.add('request ${permission.name}');
    final yes = answers[permission] ?? allowed.contains(permission);
    if (yes) allowed.add(permission);
    return yes;
  }

  @override
  Future<void> openAppSettings() async => calls.add('appSettings');

  @override
  Future<String?> loadSettings() async => settings;

  @override
  Future<void> saveSettings(String json) async => settings = json;

  @override
  Future<CameraInfo> bind(BindConfig config) async {
    _failWith(bindError);
    binds.add(config);
    return info;
  }

  @override
  Future<void> setZoom(double ratio) async => calls.add('zoom $ratio');

  @override
  Future<void> setExposure(int index) async => calls.add('exposure $index');

  @override
  Future<void> focus(Offset point) async => calls.add(
    'focus ${point.dx.toStringAsFixed(2)} ${point.dy.toStringAsFixed(2)}',
  );

  @override
  Future<void> setTorch({required bool on}) async => calls.add('torch $on');

  @override
  Future<void> setFlash(FlashMode mode) async =>
      calls.add('flash ${mode.name}');

  @override
  Future<void> setShutterKeys({required bool enabled}) async =>
      calls.add('keys $enabled');

  @override
  Future<void> setLocation({required bool enabled}) async =>
      calls.add('location $enabled');

  @override
  Future<int> freeBytes() async => free;

  @override
  Future<MediaItem> takePhoto(String name, {required bool review}) async {
    await shotGate?.future;
    _failWith(shotError);
    calls.add('photo $name review=$review');
    return MediaItem(uri: 'content://$name', name: name, isVideo: false);
  }

  @override
  Future<void> startRecording(
    String name, {
    required bool review,
    required bool audio,
  }) async {
    _failWith(recordError);
    calls.add('record $name review=$review audio=$audio');
  }

  @override
  Future<void> pauseRecording() async => calls.add('pause');

  @override
  Future<void> resumeRecording() async => calls.add('resume');

  @override
  Future<void> stopRecording() async => calls.add('stop');

  @override
  Future<List<MediaItem>> listMedia() async {
    calls.add('list');
    await listGate?.future;
    return List.of(media);
  }

  @override
  Future<Uint8List?> loadImage(String uri, int maxSide) async =>
      unreadable ? null : pixel;

  @override
  Future<MediaDetails?> details(String uri) async => mediaDetails;

  @override
  Future<void> share(MediaItem item) async => calls.add('share ${item.uri}');

  @override
  Future<bool> delete(String uri) async {
    calls.add('delete $uri');
    return deletes;
  }

  @override
  Future<bool> openLink(String link) async {
    calls.add('open $link');
    return opens;
  }

  @override
  Future<void> finishCapture(MediaItem? item) async =>
      calls.add('finish ${item?.name}');

  @override
  Future<void> discard(String uri) async => calls.add('discard $uri');
}
