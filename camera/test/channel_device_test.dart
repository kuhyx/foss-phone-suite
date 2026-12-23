import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:suite_camera/core/channel_device.dart';
import 'package:suite_camera/core/device.dart';
import 'package:suite_camera/core/types.dart';

const _channel = MethodChannel('suite_camera');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ChannelCameraDevice device;
  late List<MethodCall> calls;
  late Map<String, Object?> answers;
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() {
    calls = [];
    answers = {};
    messenger.setMockMethodCallHandler(_channel, (call) async {
      calls.add(call);
      final answer = answers[call.method];
      if (answer is PlatformException) throw answer;
      return answer;
    });
    device = ChannelCameraDevice();
  });

  Future<void> fromAndroid(Map<String, Object?> event) =>
      messenger.handlePlatformMessage(
        _channel.name,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall('event', event),
        ),
        (_) {},
      );

  test('every event Android sends is read', () async {
    final seen = <DeviceEvent>[];
    device.events.listen(seen.add);
    await fromAndroid({
      'type': 'preview',
      'width': 1440,
      'height': 1080,
      'cropWidth': 1080,
      'cropHeight': 1080,
      'rotation': 90,
      'displayRotation': 0,
      'surfaceRotates': false,
      'front': true,
    });
    await fromAndroid({'type': 'qr', 'text': 'hi'});
    await fromAndroid({'type': 'shutterKey'});
    await fromAndroid({'type': 'recording', 'millis': 1500, 'paused': true});
    await fromAndroid({
      'type': 'recorded',
      'item': {'uri': 'content://2', 'name': 'a.mp4', 'video': true},
      'problem': 'storageFull',
    });
    await fromAndroid({'type': 'recorded', 'item': null, 'problem': null});
    await fromAndroid({'type': 'cameraState', 'problem': 'inUse'});
    await fromAndroid({'type': 'relaunched', 'kind': 'video'});
    await pumpEventQueue();
    final preview = seen[0] as PreviewChanged;
    expect(preview.geometry.aspectRatio, 1);
    expect(preview.geometry.mirror, isTrue);
    expect((seen[1] as QrSeen).text, 'hi');
    expect(seen[2], isA<ShutterKey>());
    expect((seen[3] as RecordingProgress).elapsed.inMilliseconds, 1500);
    final recorded = seen[4] as RecordingFinished;
    expect(recorded.item!.isVideo, isTrue);
    expect(recorded.problem, RecordingProblem.storageFull);
    expect((seen[5] as RecordingFinished).item, isNull);
    expect((seen[6] as CameraStateChanged).problem, CameraProblem.inUse);
    expect((seen[7] as Relaunched).kind, LaunchKind.video);
  });

  const config = BindConfig(
    mode: CaptureMode.photo,
    facing: Facing.back,
    aspect: PhotoAspect.square,
    quality: VideoQuality.fhd,
    fps: 30,
    effect: PhotoEffect.none,
    flash: FlashMode.auto,
    scanQr: true,
  );

  test('binding reads what the camera can do', () async {
    answers['bind'] = {
      'textureId': 3,
      'minZoom': 0.5,
      'maxZoom': 10.0,
      'hasFlash': true,
      'minExposure': -2,
      'maxExposure': 2,
      'exposureStep': 0.5,
      'canSwitch': true,
      'qualities': ['fhd', 'hd'],
      'frameRates': [30, 60],
      'effects': ['hdr'],
    };
    final info = await device.bind(config);
    expect(info.qualities, [VideoQuality.fhd, VideoQuality.hd]);
    expect(info.frameRates, [30, 60]);
    expect(info.effects, [PhotoEffect.hdr]);
    expect((calls.single.arguments as Map)['aspect'], 'square');
  });

  test('a phone without a camera is told apart from a failure', () async {
    answers['bind'] = PlatformException(code: 'noCamera');
    await expectLater(device.bind(config), throwsA(isA<NoCameraException>()));
    answers['bind'] = PlatformException(code: 'camera');
    await expectLater(device.bind(config), throwsA(isA<PlatformException>()));
  });

  test('queries are read back', () async {
    answers = {
      'launchKind': 'secure',
      'granted': true,
      'request': false,
      'loadSettings': '{}',
      'freeBytes': 12,
      'takePhoto': {'uri': 'content://1', 'name': 'a.jpg', 'video': false},
      'listMedia': [
        {'uri': 'content://1', 'name': 'a.jpg', 'video': false},
      ],
      'loadImage': Uint8List(1),
      'details': {
        'width': 4,
        'height': 3,
        'bytes': 5,
        'takenAt': 1000,
        'durationMs': 2000,
        'location': true,
      },
      'delete': true,
      'openLink': true,
    };
    expect(await device.launchKind(), LaunchKind.secure);
    expect(await device.granted(AppPermission.camera), isTrue);
    expect(await device.request(AppPermission.location), isFalse);
    expect(await device.loadSettings(), '{}');
    expect(await device.freeBytes(), 12);
    expect((await device.takePhoto('a.jpg', review: false)).name, 'a.jpg');
    expect(await device.listMedia(), hasLength(1));
    expect(await device.loadImage('content://1', 100), hasLength(1));
    final details = (await device.details('content://1'))!;
    expect(details.duration, const Duration(seconds: 2));
    expect(details.hasLocation, isTrue);
    expect(await device.delete('content://1'), isTrue);
    expect(await device.openLink('geo:0,0'), isTrue);
  });

  test('a missing file gives nothing instead of an error', () async {
    expect(await device.details('content://1'), isNull);
    answers = {
      'loadImage': PlatformException(code: 'media'),
      'details': PlatformException(code: 'media'),
    };
    expect(await device.loadImage('content://1', 100), isNull);
    expect(await device.details('content://1'), isNull);
  });

  test('commands reach Android with their arguments', () async {
    await device.openAppSettings();
    await device.saveSettings('{}');
    await device.setZoom(2);
    await device.setExposure(1);
    await device.focus(const Offset(0.5, 0.25));
    await device.setTorch(on: true);
    await device.setFlash(FlashMode.off);
    await device.setShutterKeys(enabled: false);
    await device.setLocation(enabled: true);
    await device.startRecording('v.mp4', review: false, audio: true);
    await device.pauseRecording();
    await device.resumeRecording();
    await device.stopRecording();
    const item = MediaItem(uri: 'file:///a', name: 'a', isVideo: true);
    await device.share(item);
    await device.finishCapture(item);
    await device.finishCapture(null);
    await device.discard('file:///a');
    expect(calls.map((c) => c.method), [
      'openAppSettings',
      'saveSettings',
      'setZoom',
      'setExposure',
      'focus',
      'setTorch',
      'setFlash',
      'setShutterKeys',
      'setLocation',
      'startRecording',
      'pauseRecording',
      'resumeRecording',
      'stopRecording',
      'share',
      'finishCapture',
      'finishCapture',
      'discard',
    ]);
    expect((calls[4].arguments as Map)['y'], 0.25);
  });
}
