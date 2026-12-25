import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_camera/core/device.dart';
import 'package:suite_camera/core/settings.dart';
import 'package:suite_camera/core/types.dart';

import '../support/fake_device.dart';
import '../support/pump.dart';

void main() {
  late FakeDevice device;
  setUp(() => device = FakeDevice());

  Settings saved() => Settings.decode(device.settings);

  group('settings strip', () {
    testWidgets('flash goes auto, on, off and is remembered', (t) async {
      await t.openCamera(device);
      expect(find.byIcon(Icons.flash_auto), findsOneWidget);
      await t.pressTip('Flash: auto');
      expect(find.byIcon(Icons.flash_on), findsOneWidget);
      await t.pressTip('Flash: on');
      expect(find.byIcon(Icons.flash_off), findsOneWidget);
      expect(find.byTooltip('Flash: off'), findsOneWidget);
      expect(saved().flash, FlashMode.off);
    });

    testWidgets('a camera without flash has no flash button', (t) async {
      device.info = const CameraInfo(textureId: 1);
      await t.openCamera(device);
      expect(find.byTooltip('Flash: auto'), findsNothing);
      expect(find.byTooltip('Effect'), findsNothing);
      expect(find.byTooltip('Switch camera'), findsNothing);
      await t.pressText('Video');
      expect(find.byTooltip('Torch: off'), findsNothing);
      expect(find.byTooltip('Video quality'), findsNothing);
      expect(find.byTooltip('Frame rate'), findsNothing);
    });

    testWidgets('aspect ratio and effect are picked from menus', (t) async {
      await t.openCamera(device);
      await t.choose('Aspect ratio', '1:1');
      expect(device.binds.last.aspect, PhotoAspect.square);
      expect(find.text('1:1'), findsOneWidget);
      await t.choose('Effect', 'Night');
      expect(device.binds.last.effect, PhotoEffect.night);
      expect(find.text('Night'), findsOneWidget);
    });

    testWidgets('video has torch, quality and frame rate', (t) async {
      await t.openCamera(device);
      await t.pressText('Video');
      expect(find.byTooltip('Aspect ratio'), findsNothing);
      await t.pressTip('Torch: off');
      expect(device.calls, contains('torch true'));
      expect(find.byIcon(Icons.flashlight_on), findsOneWidget);
      expect(find.byTooltip('Torch: on'), findsOneWidget);
      await t.choose('Video quality', '4K');
      expect(device.binds.last.quality, VideoQuality.uhd);
      await t.choose('Frame rate', '60 fps');
      expect(device.binds.last.fps, 60);
      expect(find.text('60 fps'), findsOneWidget);
    });

    testWidgets('a saved choice this lens lacks shows what it uses', (t) async {
      device
        ..settings = const Settings(quality: VideoQuality.uhd, fps: 60).encode()
        ..launch = LaunchKind.video
        ..info = const CameraInfo(
          textureId: 1,
          qualities: [VideoQuality.fhd, VideoQuality.hd],
          frameRates: [24, 30],
        );
      await t.openCamera(device);
      expect(find.text('1080p'), findsOneWidget);
      expect(find.text('30 fps'), findsOneWidget);
    });

    testWidgets('location asks first and says when it was refused', (t) async {
      await t.openCamera(device);
      device.answers[AppPermission.location] = false;
      await t.pressTip('Save location: off');
      expect(find.textContaining('Location access was refused'), findsOne);
      expect(find.byTooltip('Save location: off'), findsOneWidget);
      device.answers[AppPermission.location] = true;
      await t.pressTip('Save location: off');
      expect(find.byTooltip('Save location: on'), findsOneWidget);
      expect(find.byIcon(Icons.location_on), findsOneWidget);
    });
  });

  group('taking photos', () {
    testWidgets('blinks and shows the shot in the corner', (t) async {
      await t.openCamera(device);
      expect(find.byTooltip('Last shot'), findsNothing);
      await t.tap(find.byTooltip('Take photo'));
      await t.pump();
      await t.pump();
      final blink = find.descendant(
        of: find.byType(TweenAnimationBuilder<double>),
        matching: find.byType(ColoredBox),
      );
      expect(t.widget<ColoredBox>(blink).color.a, greaterThan(0.5));
      await t.settle();
      expect(t.widget<ColoredBox>(blink).color.a, 0);
      expect(
        find.descendant(
          of: find.byTooltip('Last shot'),
          matching: find.byType(Image),
        ),
        findsOneWidget,
      );
    });

    testWidgets('the shutter shows it is still saving', (t) async {
      device.shotGate = Completer();
      await t.openCamera(device);
      await t.tap(find.byTooltip('Take photo'));
      await t.pump();
      await t.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      device.shotGate!.complete();
      await t.settle();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byIcon(Icons.circle), findsOneWidget);
    });

    testWidgets('a failed shot says so in red', (t) async {
      device.shotError = StateError('disk');
      await t.openCamera(device);
      await t.pressTip('Take photo');
      expect(find.text('The photo was not saved. Try again.'), findsOne);
      final bar = t.widget<SnackBar>(find.byType(SnackBar));
      expect(bar.backgroundColor, AppPalette.danger);
      expect(find.byTooltip('Last shot'), findsNothing);
    });

    testWidgets('a volume key works as the shutter', (t) async {
      await t.openCamera(device);
      await t.deviceSays(device, const ShutterKey());
      await t.settle();
      expect(find.byTooltip('Last shot'), findsOneWidget);
    });

    testWidgets('the timer counts down in the picture', (t) async {
      await t.openCamera(device);
      expect(find.byIcon(Icons.timer_off_outlined), findsOneWidget);
      await t.pressTip('Timer: off');
      expect(find.byIcon(Icons.timer_3), findsOneWidget);
      await t.tap(find.byTooltip('Take photo'));
      await t.pump();
      expect(find.text('3'), findsOneWidget);
      await t.pump(const Duration(seconds: 1));
      expect(find.text('2'), findsOneWidget);
      await t.pump(const Duration(seconds: 1));
      expect(find.text('1'), findsOneWidget);
      expect(find.byTooltip('Last shot'), findsNothing);
      await t.pump(const Duration(seconds: 1));
      await t.settle();
      expect(find.byTooltip('Last shot'), findsOneWidget);
    });

    testWidgets('the long timer stops when the app is left', (t) async {
      await t.openCamera(device);
      await t.pressTip('Timer: off');
      await t.pressTip('Timer: 3 s');
      expect(find.byIcon(Icons.timer_10), findsOneWidget);
      expect(find.byTooltip('Timer: 10 s'), findsOneWidget);
      await t.tap(find.byTooltip('Take photo'));
      await t.pump();
      expect(find.text('10'), findsOneWidget);
      t.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pump(const Duration(seconds: 11));
      expect(find.text('10'), findsNothing);
      expect(device.calls.where((c) => c.startsWith('photo')), isEmpty);
    });

    testWidgets('the front camera is one press away', (t) async {
      await t.openCamera(device);
      await t.pressTip('Switch camera');
      expect(device.binds.last.facing, Facing.front);
    });
  });

  group('recording', () {
    setUp(() {
      device
        ..launch = LaunchKind.video
        ..allowed.add(AppPermission.microphone);
    });

    testWidgets('the camera switch is a plain icon button', (t) async {
      await t.openCamera(device);
      expect(t.getSize(find.byTooltip('Switch camera')), const Size.square(48));
    });

    testWidgets('shows the time, pauses, resumes and stops', (t) async {
      await t.openCamera(device);
      await t.pressTip('Start recording');
      expect(find.text('0:00'), findsOneWidget);
      await t.deviceSays(
        device,
        const RecordingProgress(Duration(seconds: 65), paused: false),
      );
      expect(find.text('1:05'), findsOneWidget);
      expect(t.getSize(find.byTooltip('Pause')), const Size.square(48));
      expect(
        t.getSize(find.byTooltip('Stop recording')),
        const Size.square(72),
      );
      expect(find.byIcon(Icons.fiber_manual_record), findsOneWidget);

      await t.pressTip('Pause');
      expect(device.calls.last, 'pause');
      await t.deviceSays(
        device,
        const RecordingProgress(Duration(seconds: 66), paused: true),
      );
      await t.pressTip('Resume');
      expect(device.calls.last, 'resume');

      await t.pressTip('Stop recording');
      expect(device.calls.last, 'stop');
      await t.deviceSays(device, const RecordingFinished(item: clip));
      expect(find.byTooltip('Start recording'), findsOneWidget);
      expect(find.text('1:06'), findsNothing);
      expect(find.byTooltip('Last shot'), findsOneWidget);
    });

    testWidgets('nothing that would cut it off can be pressed', (t) async {
      await t.openCamera(device);
      await t.pressTip('Start recording');
      final binds = device.binds.length;
      for (final tip in ['Switch camera', 'Video quality', 'Frame rate']) {
        await t.pressTip(tip);
      }
      await t.pressText('Photo');
      expect(device.binds, hasLength(binds));
      expect(find.byTooltip('Stop recording'), findsOneWidget);
      // Zooming goes on.
      await t.pressText('2×');
      expect(device.calls.last, 'zoom 2.0');
    });

    testWidgets('tells why it stopped by itself', (t) async {
      await t.openCamera(device);
      await t.pressTip('Start recording');
      await t.deviceSays(
        device,
        const RecordingFinished(
          item: clip,
          problem: RecordingProblem.storageFull,
        ),
      );
      expect(find.textContaining('Storage is full.'), findsOneWidget);
      expect(find.byTooltip('Last shot'), findsOneWidget);
    });

    testWidgets('without the microphone it says there is no sound', (t) async {
      device.answers[AppPermission.microphone] = false;
      await t.openCamera(device);
      await t.pressTip('Start recording');
      expect(find.textContaining('recording without sound'), findsOneWidget);
      expect(find.byTooltip('Stop recording'), findsOneWidget);
    });
  });
}
