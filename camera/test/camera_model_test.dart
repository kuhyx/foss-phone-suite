import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:suite_camera/core/camera_model.dart';
import 'package:suite_camera/core/device.dart';
import 'package:suite_camera/core/types.dart';

import 'support/fake_device.dart';

void main() {
  late FakeDevice device;
  late CameraModel model;
  late List<String> notices;

  setUp(() {
    device = FakeDevice();
    notices = [];
    model = CameraModel(device, now: () => DateTime(2026, 12, 23, 9, 5, 3, 7))
      ..onNotice = (text, {required error}) => notices.add(text);
  });

  Future<void> start() => model.start();

  test('asks for the camera and shows the newest shot', () async {
    device.media = [photo, clip];
    device.allowed.clear();
    device.answers[AppPermission.camera] = true;
    await start();
    expect(device.calls, contains('request camera'));
    expect(model.info!.textureId, 7);
    expect(model.latest, photo);
    expect(device.binds.single.scanQr, isTrue);
  });

  test('without the permission nothing binds until it is given', () async {
    device.allowed.clear();
    await start();
    expect(model.denied, isTrue);
    expect(device.binds, isEmpty);
    await model.resumed();
    expect(device.binds, isEmpty);
    await model.askAgain();
    expect(device.calls, contains('appSettings'));
    device.allowed.add(AppPermission.camera);
    await model.resumed();
    expect(model.denied, isFalse);
    expect(device.binds, hasLength(1));
  });

  test('a permission given on the second ask binds at once', () async {
    device.allowed.clear();
    await start();
    device.answers[AppPermission.camera] = true;
    await model.askAgain();
    expect(model.denied, isFalse);
    expect(device.binds, hasLength(1));
  });

  test('no camera and a failed camera are said plainly', () async {
    device.bindError = const NoCameraException();
    await start();
    expect(model.failure, 'Missing');
    device.bindError = StateError('boom');
    await model.retry();
    expect(model.failure, contains('boom'));
    device.bindError = PlatformException(code: 'camera', message: 'in the way');
    await model.retry();
    expect(model.failure, 'in the way');
    device.bindError = PlatformException(code: 'camera');
    await model.retry();
    expect(model.failure, 'camera');
    device.bindError = null;
    await model.retry();
    expect(model.failure, isNull);
  });

  test('another app taking the camera shows until it is back', () async {
    await start();
    device.send(const CameraStateChanged(CameraProblem.inUse));
    expect(model.failure, 'Busy');
    device.send(const CameraStateChanged(CameraProblem.disabled));
    expect(model.failure, 'Disabled');
    device.send(const CameraStateChanged(CameraProblem.failed));
    expect(model.failure, 'Stopped');
    device.send(const CameraStateChanged(null));
    expect(model.failure, isNull);
  });

  test('a photo is named by its time and becomes the thumbnail', () async {
    await start();
    await model.shutter();
    expect(
      device.calls,
      contains('photo IMG_20261223_090503_007.jpg review=false'),
    );
    expect(model.latest!.name, startsWith('IMG_'));
    expect(model.shots, 1);
    expect(model.busy, isFalse);
  });

  test('full storage and a failed shot are explained', () async {
    await start();
    device.free = 1000;
    await model.shutter();
    expect(notices.single, '✕ Full');
    expect(device.calls.where((c) => c.startsWith('photo')), isEmpty);
    device
      ..free = 1 << 40
      ..shotError = StateError('x');
    await model.shutter();
    expect(notices.last, '✕ Unsaved: Bad state: x');
    expect(model.busy, isFalse);
  });

  test('a second press while saving does nothing', () async {
    await start();
    device.shotGate = Completer<void>();
    final first = model.shutter();
    await pumpEventQueue();
    await model.shutter();
    device.shotGate!.complete();
    await first;
    expect(model.shots, 1);
  });

  test('the timer counts down, can be cancelled, then shoots', () {
    fakeAsync((time) {
      unawaited(start());
      time.flushMicrotasks();
      model.cycleTimer();
      expect(model.settings.timer, 3);
      unawaited(model.shutter());
      time.elapse(const Duration(seconds: 1));
      expect(model.countdown, 2);
      device.send(const ShutterKey());
      time.elapse(const Duration(seconds: 5));
      expect(model.countdown, isNull);
      expect(model.shots, 0);
      unawaited(model.shutter());
      time.elapse(const Duration(seconds: 3));
      expect(model.shots, 1);
      model
        ..cycleTimer()
        ..cycleTimer();
      expect(model.settings.timer, 0);
    });
  });

  test('leaving the app stops the countdown', () {
    fakeAsync((time) {
      unawaited(start());
      time.flushMicrotasks();
      model.cycleTimer();
      unawaited(model.shutter());
      model.paused();
      time.elapse(const Duration(seconds: 5));
      expect(model.shots, 0);
    });
  });

  test('settings are remembered', () async {
    await start();
    model
      ..cycleFlash()
      ..cycleTimer()
      ..toggleGrid();
    await model.setAspect(PhotoAspect.square);
    await model.setQuality(VideoQuality.hd);
    await model.setFrameRate(60);
    final again = CameraModel(device);
    await again.start();
    expect(again.settings.flash, FlashMode.on);
    expect(again.settings.timer, 3);
    expect(again.settings.grid, isTrue);
    expect(again.settings.aspect, PhotoAspect.square);
    expect(again.settings.quality, VideoQuality.hd);
    expect(again.settings.fps, 60);
    expect(device.binds.last.flash, FlashMode.on);
  });

  test('broken settings fall back to the defaults', () async {
    device.settings = '{"timer": "soon"';
    await start();
    expect(model.settings.timer, 0);
  });

  test('flash goes auto, on, off', () async {
    await start();
    model
      ..cycleFlash()
      ..cycleFlash()
      ..cycleFlash();
    expect(device.calls.where((c) => c.startsWith('flash')), [
      'flash on',
      'flash off',
      'flash auto',
    ]);
  });

  test('zoom stays inside the lens range and lists its buttons', () async {
    await start();
    expect(model.zoomSteps, [0.6, 1, 2]);
    model.zoomTo(100);
    expect(model.zoom, 8);
    model.zoomTo(0.1);
    expect(model.zoom, 0.6);
    device.info = const CameraInfo(textureId: 1);
    await model.switchFacing();
    expect(model.zoomSteps, [1]);
    expect(model.zoom, 1);
    expect(device.binds.last.facing, Facing.front);
    await model.switchFacing();
    expect(device.binds.last.facing, Facing.back);
  });

  test('a tap focuses where the finger is and exposure is bounded', () async {
    await start();
    model.tapFocus(const Offset(0.5, 0.5));
    expect(device.calls.where((c) => c.startsWith('focus')), isEmpty);
    device.send(const PreviewChanged(portrait));
    model.tapFocus(const Offset(0.25, 0.1));
    expect(device.calls, contains('focus 0.10 0.75'));
    expect(model.focusPoint, const Offset(0.25, 0.1));
    model
      ..setExposure(99)
      ..setExposure(99);
    expect(model.exposure, 6);
    expect(device.calls.where((c) => c == 'exposure 6'), hasLength(1));
  });

  test('effects and modes rebind the camera', () async {
    await start();
    await model.setEffect(PhotoEffect.night);
    expect(device.binds.last.effect, PhotoEffect.night);
    expect(device.binds.last.scanQr, isFalse);
    await model.setMode(CaptureMode.video);
    expect(device.binds.last.mode, CaptureMode.video);
    expect(device.binds.last.effect, PhotoEffect.none);
    final count = device.binds.length;
    await model.setMode(CaptureMode.video);
    expect(device.binds, hasLength(count));
  });

  test('records with sound, pauses, and keeps the video', () async {
    device.answers[AppPermission.microphone] = true;
    await start();
    await model.setMode(CaptureMode.video);
    model.toggleTorch();
    await model.shutter();
    expect(
      device.calls,
      contains('record VID_20261223_090503_007.mp4 review=false audio=true'),
    );
    expect(model.recording, isTrue);
    device.send(const RecordingProgress(Duration(seconds: 4), paused: false));
    expect(model.elapsed, const Duration(seconds: 4));
    model.togglePause();
    device.send(const RecordingProgress(Duration(seconds: 5), paused: true));
    model.togglePause();
    await model.switchFacing();
    await model.setMode(CaptureMode.photo);
    expect(model.mode, CaptureMode.video);
    await model.shutter();
    expect(device.calls, containsAllInOrder(['pause', 'resume', 'stop']));
    device.send(const RecordingFinished(item: clip));
    expect(model.recording, isFalse);
    expect(model.latest, clip);
    expect(model.torch, isTrue);
  });

  test('without the microphone the video is silent and says so', () async {
    await start();
    await model.setMode(CaptureMode.video);
    await model.shutter();
    expect(notices.single, '🔇 Muted');
    expect(device.calls.last, endsWith('audio=false'));
  });

  test('recording problems are explained', () async {
    await start();
    await model.setMode(CaptureMode.video);
    device.free = 1;
    await model.shutter();
    expect(model.recording, isFalse);
    expect(notices.last, '✕ Full');
    device
      ..free = 1 << 40
      ..recordError = StateError('x');
    await model.shutter();
    expect(model.recording, isFalse);
    expect(notices.last, startsWith('✕ Recording: '));
    for (final (problem, words) in [
      (RecordingProblem.storageFull, '✕ Full'),
      (RecordingProblem.interrupted, '✓ Saved'),
      (RecordingProblem.failed, '✕ Recording'),
    ]) {
      device.send(RecordingFinished(item: clip, problem: problem));
      expect(notices.last, contains(words));
    }
    device.send(const RecordingFinished(problem: RecordingProblem.interrupted));
    expect(notices.last, '✕ Recording');
  });

  test('location is off until switched on and allowed', () async {
    await start();
    expect(model.settings.location, isFalse);
    device.answers[AppPermission.location] = false;
    await model.toggleLocation();
    expect(model.settings.location, isFalse);
    expect(notices.single, contains('Location'));
    device.answers[AppPermission.location] = true;
    await model.toggleLocation();
    expect(model.settings.location, isTrue);
    expect(device.calls, contains('location true'));
    await model.toggleLocation();
    expect(device.calls, contains('location false'));
  });

  test('a saved location setting is dropped if access was taken', () async {
    device.settings = '{"location": true}';
    await start();
    expect(model.settings.location, isFalse);
    device.allowed.add(AppPermission.location);
    device.settings = '{"location": true}';
    final again = CameraModel(device);
    await again.start();
    expect(device.calls, contains('location true'));
  });

  test('a QR code shows once until dismissed or changed', () async {
    await start();
    device.send(const QrSeen('https://example.org'));
    expect(model.qr, 'https://example.org');
    model.dismissQr();
    device.send(const QrSeen('https://example.org'));
    expect(model.qr, isNull);
    device.send(const QrSeen('other'));
    expect(model.qr, 'other');
    await model.openQr();
    expect(device.calls, contains('open other'));
    device.opens = false;
    await model.openQr();
    expect(notices.single, '✕ Unopenable');
    await model.setMode(CaptureMode.video);
    expect(model.qr, isNull);
  });

  test('from the lock screen only this session is visible', () async {
    device
      ..launch = LaunchKind.secure
      ..media = [photo];
    await start();
    expect(device.calls, isNot(contains('list')));
    expect(model.latest, isNull);
    expect(await model.gallery(), isEmpty);
    await model.shutter();
    final shot = model.latest!;
    expect(await model.gallery(), [shot]);
    expect(await model.delete(shot), isTrue);
    expect(await model.gallery(), isEmpty);
    expect(model.latest, isNull);
  });

  test('the gallery lists shots and deleting updates the thumbnail', () async {
    device.media = [photo, clip];
    await start();
    expect(await model.gallery(), [photo, clip]);
    device.deletes = false;
    expect(await model.delete(photo), isFalse);
    expect(model.latest, photo);
    device
      ..deletes = true
      ..media = [clip];
    await model.delete(photo);
    expect(model.latest, clip);
  });

  test('a capture intent reviews the shot before answering', () async {
    device.launch = LaunchKind.imageCapture;
    await start();
    expect(model.forResult, isTrue);
    expect(device.calls, isNot(contains('list')));
    expect(device.binds.single.scanQr, isFalse);
    await model.shutter();
    final shot = model.review!;
    expect(device.calls.join(), contains('review=true'));
    await model.shutter();
    expect(model.shots, 1);
    await model.retake();
    expect(device.calls, contains('discard ${shot.uri}'));
    expect(model.review, isNull);
    await model.shutter();
    await model.accept();
    expect(device.calls.last, 'finish ${shot.name}');
    await model.cancelCapture();
    expect(device.calls.last, 'finish null');
  });

  test('video intents open in video mode', () async {
    device.launch = LaunchKind.videoCapture;
    await start();
    expect(model.mode, CaptureMode.video);
    await model.shutter();
    expect(device.calls.join(), contains('review=true'));
    device.send(const RecordingFinished(item: clip));
    expect(model.review, clip);
  });

  test('being opened again for video switches the mode', () async {
    await start();
    device.send(const Relaunched(LaunchKind.video));
    await pumpEventQueue();
    expect(model.mode, CaptureMode.video);
    device.send(const Relaunched(LaunchKind.normal));
    await pumpEventQueue();
    expect(model.mode, CaptureMode.photo);
    model.dispose();
    device.send(const ShutterKey());
  });
}
