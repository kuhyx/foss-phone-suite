import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:kuhy_diagnostics/src/check.dart';
import 'package:kuhy_diagnostics/src/device.dart';
import 'package:kuhy_diagnostics/src/judge.dart';
import 'package:kuhy_diagnostics/src/sound.dart';
import 'package:suite_kit/suite_kit.dart';

/// Runs a check that needs no hands.
Future<Result> runAutomatic(Check check, Device device, SuiteSystem system) async => switch (check) {
  Check.battery => judgeBattery(await device.battery()),
  Check.storage => testStorage((await device.info()).cache),
  Check.accelerometer => await _sensor(check, device, Sensor.accelerometer),
  Check.gyroscope => await _sensor(check, device, Sensor.gyroscope),
  Check.compass => await _sensor(check, device, Sensor.compass),
  Check.barometer => await _sensor(check, device, Sensor.barometer),
  Check.vibration => await _vibration(device),
  Check.speakers => await _speakers(device, system),
  Check.mobile => judgeSim(await device.radio(check.name)),
  _ => judgeRadio(await device.radio(check.name)),
};

Future<Result> _sensor(Check check, Device device, Sensor sensor) async =>
    judgeSensor(check, await device.samples(sensor, const Duration(seconds: 1)));

Future<Result> _vibration(Device device) async {
  if (!await device.vibrationOn()) {
    return const Result.untested("Vibration is off in the phone's settings. Turn it on, then test again.");
  }
  final still = await device.samples(Sensor.accelerometer, const Duration(milliseconds: 500));
  await device.vibrate(const Duration(milliseconds: 900));
  final shaken = await device.samples(Sensor.accelerometer, const Duration(milliseconds: 700));
  return judgeVibration(still, shaken);
}

/// Each speaker gets a pitch of its own, so the microphone can tell which one is silent.
Future<Result> _speakers(Device device, SuiteSystem system) async {
  if (!await system.request([SuitePermission.microphone])) {
    return const Result.untested('Needs the microphone permission');
  }
  const top = 1000.0;
  const bottom = 1500.0;
  final before = await device.volume();
  await device.setVolume(0.7);
  try {
    final recording = device.record(const Duration(milliseconds: 2400));
    await device.play(tones([(top, 0), (0, bottom)], const Duration(milliseconds: 800)));
    final sound = await recording;
    return judgeSpeakers(heard(sound, top), heard(sound, bottom));
  } finally {
    await device.setVolume(before);
  }
}

/// Writes random bytes to the flash memory and reads them back.
Result testStorage(String folder) {
  const size = 16 << 20;
  final file = File('$folder/storage_test');
  final random = Random();
  final data = Uint32List.fromList([for (var i = 0; i < size ~/ 4; i++) random.nextInt(1 << 32)]);
  final bytes = Uint8List.sublistView(data);
  try {
    final watch = Stopwatch()..start();
    file.writeAsBytesSync(bytes, flush: true);
    final speed = size / max(1, watch.elapsedMicroseconds);
    return listEquals(file.readAsBytesSync(), bytes)
        ? Result.passed('Reads back what it wrote, ${speed.round()} MB/s')
        : const Result.failed('Reads back something else than it wrote');
  } on FileSystemException catch (e) {
    return Result.failed(e.osError?.message ?? e.message);
  } finally {
    if (file.existsSync()) file.deleteSync();
  }
}
