import 'dart:typed_data';

import 'package:flutter/services.dart';

enum Sensor { accelerometer, gyroscope, compass, barometer, light, proximity }

enum RadioState { absent, off, on }

/// What the phone is; nothing that tells one phone from another of its kind.
class PhoneInfo {
  const new({
    required this.name,
    required this.android,
    required this.patch,
    required this.cache,
    this.records,
    this.app,
  });

  final String name;
  final String android;
  final String patch;

  /// Folder for files nobody misses.
  final String cache;

  /// Folder that a computer can read with adb; null when the storage is not there.
  final String? records;

  /// Version of this app.
  final String? app;
}

class Battery {
  const new({
    required this.level,
    required this.health,
    required this.temperature,
    required this.plugged,
    this.charge,
    this.capacity,
    this.cycles,
  });

  factory of(Map<Object?, Object?> raw) => Battery(
    level: raw['level']! as int,
    health: raw['health']! as String,
    temperature: raw['temperature']! as double,
    plugged: raw['plugged']! as bool,
    charge: raw['charge'] as double?,
    capacity: raw['capacity'] as double?,
    cycles: raw['cycles'] as int?,
  );

  /// Percent.
  final int level;
  final String health;

  /// °C.
  final double temperature;

  final bool plugged;

  /// mAh in it now.
  final double? charge;

  /// mAh it was built to hold.
  final double? capacity;

  /// How often it was charged from empty to full, in sum.
  final int? cycles;
}

/// The live picture of a camera as a Flutter texture.
class CameraView {
  const new({
    required this.texture,
    required this.width,
    required this.height,
    required this.turns,
    required this.mirror,
  });

  final int texture;

  /// Size before [turns].
  final double width;
  final double height;

  /// Clockwise quarter turns that make it upright.
  final int turns;
  final bool mirror;
}

/// The phone's parts, over one channel. Throws a [PlatformException] with the code `absent`
/// for a part that is not there.
class Device {
  const new({this.onMeasured});

  /// Gets every raw answer a verdict rests on.
  final void Function(String what, Object? value)? onMeasured;

  static const methods = MethodChannel('kuhy_diagnostics/device');
  static const screen = EventChannel('kuhy_diagnostics/screen');

  /// Fires when the power button turns the screen off.
  Stream<void> get screenOffs => screen.receiveBroadcastStream();

  Future<PhoneInfo> info() async {
    final raw = (await methods.invokeMapMethod<String, String?>('info'))!;
    return PhoneInfo(
      name: raw['name']!,
      android: raw['android']!,
      patch: raw['patch']!,
      cache: raw['cache']!,
      records: raw['records'],
      app: raw['app'],
    );
  }

  Future<Battery> battery() async {
    final raw = (await methods.invokeMethod<Map<Object?, Object?>>('battery'))!;
    onMeasured?.call('battery', raw);
    return Battery.of(raw);
  }

  /// [name] is one of wifi, bluetooth, nfc, gps, mobile.
  Future<RadioState> radio(String name) async =>
      RadioState.values.byName((await methods.invokeMethod<String>('radio', {'name': name}))!);

  /// What [sensor] says during [time]; null when the phone has none.
  Future<List<List<double>>?> samples(Sensor sensor, Duration time) async {
    final raw = await methods.invokeListMethod<Object?>('samples', {
      'sensor': sensor.name,
      'ms': time.inMilliseconds,
    });
    final readings = raw?.map((values) => (values! as List).cast<double>()).toList();
    onMeasured?.call(sensor.name, readings);
    return readings;
  }

  /// Whether the settings let the phone vibrate at all.
  Future<bool> vibrationOn() async => (await methods.invokeMethod<bool>('vibrationOn'))!;

  Future<void> vibrate(Duration time) => methods.invokeMethod('vibrate', {'ms': time.inMilliseconds});

  /// Plays 16-bit stereo and returns when it is over.
  Future<void> play(Int16List sound, {bool earpiece = false}) =>
      methods.invokeMethod('play', {'sound': Uint8List.sublistView(sound), 'earpiece': earpiece});

  /// Records both microphones as 16-bit stereo.
  Future<Int16List> record(Duration time) async {
    final raw = (await methods.invokeMethod<Uint8List>('record', {'ms': time.inMilliseconds}))!;
    // A copy starts at an even address, which the view of 16-bit numbers needs.
    return Uint8List.fromList(raw).buffer.asInt16List();
  }

  /// Media volume, 0 to 1.
  Future<double> volume() async => (await methods.invokeMethod<double>('volume'))!;

  Future<void> setVolume(double volume) => methods.invokeMethod('setVolume', {'volume': volume});

  Future<void> setTorch({required bool on}) => methods.invokeMethod('torch', {'on': on});

  /// Whether a saved finger was recognised; false when the user gave up.
  Future<bool> fingerprint() async => (await methods.invokeMethod<bool>('fingerprint'))!;

  /// Whether swipes from the edges belong to this app instead of going back.
  Future<void> ownEdges({required bool on}) => methods.invokeMethod('ownEdges', {'on': on});

  Future<CameraView> openCamera({required bool front}) async {
    final raw = (await methods.invokeMapMethod<String, Object?>('openCamera', {'front': front}))!;
    return CameraView(
      texture: raw['texture']! as int,
      width: (raw['width']! as int).toDouble(),
      height: (raw['height']! as int).toDouble(),
      turns: raw['turns']! as int,
      mirror: raw['mirror']! as bool,
    );
  }

  /// Path of the photo in the cache folder.
  Future<String> takePhoto() async => (await methods.invokeMethod<String>('takePhoto'))!;

  Future<void> closeCamera() => methods.invokeMethod('closeCamera');
}
