import 'dart:async';

import 'package:flutter/services.dart';
import 'package:suite_camera/core/device.dart';
import 'package:suite_camera/core/preview_geometry.dart';
import 'package:suite_camera/core/types.dart';

/// [CameraDevice] over the Kotlin channel.
class ChannelCameraDevice implements CameraDevice {
  new() {
    _channel.setMethodCallHandler((call) async {
      final event = _event(call.arguments as Map<Object?, Object?>);
      _events.add(event);
    });
  }

  static const _channel = MethodChannel('suite_camera');
  final _events = StreamController<DeviceEvent>.broadcast();

  static DeviceEvent _event(Map<Object?, Object?> map) => switch (map['type']) {
    'preview' => PreviewChanged(
      PreviewGeometry(
        buffer: _size(map['width'], map['height']),
        crop: _size(map['cropWidth'], map['cropHeight']),
        rotation: map['rotation']! as int,
        displayRotation: map['displayRotation']! as int,
        surfaceRotates: map['surfaceRotates']! as bool,
        front: map['front']! as bool,
      ),
    ),
    'qr' => QrSeen(map['text']! as String),
    'shutterKey' => const ShutterKey(),
    'recording' => RecordingProgress(
      Duration(milliseconds: map['millis']! as int),
      paused: map['paused']! as bool,
    ),
    'recorded' => RecordingFinished(
      item: map['item'] == null ? null : _item(map['item']),
      problem: RecordingProblem.values.asNameMap()[map['problem']],
    ),
    'cameraState' => CameraStateChanged(
      CameraProblem.values.asNameMap()[map['problem']],
    ),
    _ => Relaunched(LaunchKind.values.byName(map['kind']! as String)),
  };

  static Size _size(Object? width, Object? height) =>
      Size((width! as int).toDouble(), (height! as int).toDouble());

  static MediaItem _item(Object? raw) {
    final map = raw! as Map<Object?, Object?>;
    return MediaItem(
      uri: map['uri']! as String,
      name: map['name']! as String,
      isVideo: map['video']! as bool,
    );
  }

  Future<T?> _call<T>(String method, [Map<String, Object?>? arguments]) =>
      _channel.invokeMethod<T>(method, arguments);

  @override
  Stream<DeviceEvent> get events => _events.stream;

  @override
  Future<LaunchKind> launchKind() async =>
      LaunchKind.values.byName((await _call<String>('launchKind'))!);

  @override
  Future<bool> granted(AppPermission permission) async =>
      (await _call<bool>('granted', {'permission': permission.name}))!;

  @override
  Future<bool> request(AppPermission permission) async =>
      (await _call<bool>('request', {'permission': permission.name}))!;

  @override
  Future<void> openAppSettings() => _call('openAppSettings');

  @override
  Future<String?> loadSettings() => _call('loadSettings');

  @override
  Future<void> saveSettings(String json) =>
      _call('saveSettings', {'json': json});

  @override
  Future<CameraInfo> bind(BindConfig config) async {
    final Map<String, Object?> map;
    try {
      map = (await _channel.invokeMapMethod<String, Object?>('bind', {
        'mode': config.mode.name,
        'facing': config.facing.name,
        'aspect': config.aspect.name,
        'quality': config.quality.name,
        'fps': config.fps,
        'effect': config.effect.name,
        'flash': config.flash.name,
        'scanQr': config.scanQr,
      }))!;
    } on PlatformException catch (error) {
      if (error.code == 'noCamera') throw const NoCameraException();
      rethrow;
    }
    List<T> named<T extends Enum>(List<T> values, String key) => [
      for (final name in map[key]! as List<Object?>)
        values.byName(name! as String),
    ];
    return CameraInfo(
      textureId: map['textureId']! as int,
      minZoom: map['minZoom']! as double,
      maxZoom: map['maxZoom']! as double,
      hasFlash: map['hasFlash']! as bool,
      minExposure: map['minExposure']! as int,
      maxExposure: map['maxExposure']! as int,
      exposureStep: map['exposureStep']! as double,
      canSwitch: map['canSwitch']! as bool,
      qualities: named(VideoQuality.values, 'qualities'),
      frameRates: (map['frameRates']! as List<Object?>).cast<int>(),
      effects: named(PhotoEffect.values, 'effects'),
    );
  }

  @override
  Future<void> setZoom(double ratio) => _call('setZoom', {'ratio': ratio});

  @override
  Future<void> setExposure(int index) => _call('setExposure', {'index': index});

  @override
  Future<void> focus(Offset point) =>
      _call('focus', {'x': point.dx, 'y': point.dy});

  @override
  Future<void> setTorch({required bool on}) => _call('setTorch', {'on': on});

  @override
  Future<void> setFlash(FlashMode mode) =>
      _call('setFlash', {'mode': mode.name});

  @override
  Future<void> setShutterKeys({required bool enabled}) =>
      _call('setShutterKeys', {'enabled': enabled});

  @override
  Future<void> setLocation({required bool enabled}) =>
      _call('setLocation', {'enabled': enabled});

  @override
  Future<int> freeBytes() async => (await _call<int>('freeBytes'))!;

  @override
  Future<MediaItem> takePhoto(String name, {required bool review}) async =>
      _item(await _call<Object>('takePhoto', {'name': name, 'review': review}));

  @override
  Future<void> startRecording(
    String name, {
    required bool review,
    required bool audio,
  }) =>
      _call('startRecording', {'name': name, 'review': review, 'audio': audio});

  @override
  Future<void> pauseRecording() => _call('pauseRecording');

  @override
  Future<void> resumeRecording() => _call('resumeRecording');

  @override
  Future<void> stopRecording() => _call('stopRecording');

  @override
  Future<List<MediaItem>> listMedia() async => [
    for (final raw in (await _call<List<Object?>>('listMedia'))!) _item(raw),
  ];

  @override
  Future<Uint8List?> loadImage(String uri, int maxSide) async {
    try {
      return await _call<Uint8List>('loadImage', {
        'uri': uri,
        'maxSide': maxSide,
      });
    } on PlatformException {
      // The file is gone or unreadable; the screen says so.
      return null;
    }
  }

  @override
  Future<MediaDetails?> details(String uri) async {
    final Map<String, Object?>? map;
    try {
      map = await _channel.invokeMapMethod<String, Object?>('details', {
        'uri': uri,
      });
    } on PlatformException {
      return null;
    }
    if (map == null) return null;
    final duration = map['durationMs'] as int?;
    return MediaDetails(
      width: map['width']! as int,
      height: map['height']! as int,
      bytes: map['bytes']! as int,
      takenAt: DateTime.fromMillisecondsSinceEpoch(map['takenAt']! as int),
      duration: duration == null ? null : Duration(milliseconds: duration),
      hasLocation: map['location']! as bool,
    );
  }

  @override
  Future<void> share(MediaItem item) =>
      _call('share', {'uri': item.uri, 'video': item.isVideo});

  @override
  Future<bool> delete(String uri) async =>
      (await _call<bool>('delete', {'uri': uri}))!;

  @override
  Future<bool> openLink(String link) async =>
      (await _call<bool>('openLink', {'link': link}))!;

  @override
  Future<void> finishCapture(MediaItem? item) =>
      _call('finishCapture', {'uri': item?.uri, 'video': item?.isVideo});

  @override
  Future<void> discard(String uri) => _call('discard', {'uri': uri});
}
