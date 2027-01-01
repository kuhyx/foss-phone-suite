import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_camera/core/device.dart';
import 'package:suite_camera/core/preview_geometry.dart';
import 'package:suite_camera/core/types.dart';

import '../support/fake_device.dart';
import '../support/pump.dart';

void main() {
  late FakeDevice device;
  setUp(() => device = FakeDevice());

  testWidgets('waits for the picture, then shows it undistorted', (t) async {
    await t.openCamera(device, preview: false);
    expect(find.byType(AppProgress), findsOneWidget);
    await t.deviceSays(device, const PreviewChanged(portrait));
    expect(find.byType(AppProgress), findsNothing);
    final shown = t.getSize(viewfinder);
    expect(shown.width / shown.height, closeTo(3 / 4, 0.01));
    expect(t.widget<Texture>(find.byType(Texture)).textureId, 7);
    // On screen the sideways buffer stands upright and fills the frame.
    final picture = t.getRect(find.byType(Texture));
    expect(picture.width, closeTo(shown.width, 0.5));
    expect(picture.height, closeTo(shown.height, 0.5));
  });

  testWidgets('a square photo is framed square', (t) async {
    await t.openCamera(device, preview: false);
    await t.deviceSays(
      device,
      const PreviewChanged(
        PreviewGeometry(
          buffer: Size(400, 300),
          crop: Size(300, 300),
          rotation: 90,
          displayRotation: 0,
          surfaceRotates: false,
          front: false,
        ),
      ),
    );
    final shown = t.getSize(viewfinder);
    expect(shown.width, closeTo(shown.height, 0.5));
  });

  testWidgets('a tap focuses there and offers the exposure slider', (t) async {
    await t.openCamera(device);
    expect(find.byType(Slider), findsNothing);
    final box = t.getRect(viewfinder);
    final spot = box.topLeft + Offset(box.width / 4, box.height / 2);
    await t.tapAt(spot);
    await t.pump();
    expect(device.calls, contains('focus 0.50 0.75'));
    final mark = t.getCenter(find.byIcon(Icons.center_focus_weak));
    expect((mark - spot).distance, lessThan(1));

    final slider = t.getRect(find.byType(Slider));
    await t.tapAt(slider.centerRight - const Offset(30, 0));
    await t.pump();
    expect(device.calls, contains('exposure 6'));
    expect(t.widget<Slider>(find.byType(Slider)).label, '+2.0 EV');
    await t.tapAt(slider.centerLeft + const Offset(30, 0));
    await t.pump();
    expect(t.widget<Slider>(find.byType(Slider)).label, '-2.0 EV');
  });

  testWidgets('screen readers hear the exposure', (t) async {
    final semantics = t.ensureSemantics();
    await t.openCamera(device);
    await t.tap(viewfinder);
    await t.pump();
    expect(find.semantics.byValue('Exposure 0.0 EV'), findsOne);
    t.semantics.increase(find.semantics.byValue('Exposure 0.0 EV'));
    await t.pump();
    expect(find.semantics.byValue('Exposure +0.3 EV'), findsOne);
    semantics.dispose();
  });

  testWidgets('a camera with fixed exposure only gets the mark', (t) async {
    device.info = const CameraInfo(textureId: 1);
    await t.openCamera(device);
    await t.tap(viewfinder);
    await t.pump();
    expect(find.byIcon(Icons.center_focus_weak), findsOneWidget);
    expect(find.byType(Slider), findsNothing);
    // One lens without zoom needs no zoom buttons either.
    expect(find.text('1×'), findsNothing);
  });

  testWidgets('a screen reader focuses in the middle', (t) async {
    await t.openCamera(device);
    t.semantics.tap(find.semantics.byLabel('Focus in the middle'));
    await t.pump();
    expect(device.calls, contains('focus 0.50 0.50'));
  });

  testWidgets('a key focuses in the middle', (t) async {
    await t.openCamera(device);
    Actions.invoke(t.element(viewfinder), const ActivateIntent());
    await t.pump();
    expect(device.calls, contains('focus 0.50 0.50'));
  });

  testWidgets('lens buttons zoom and the active one shows it', (t) async {
    await t.openCamera(device);
    expect(find.text('0.6×'), findsOneWidget);
    await t.pressText('2×');
    expect(device.calls, contains('zoom 2.0'));
    await t.pressText('0.6×');
    expect(device.calls, contains('zoom 0.6'));
  });

  testWidgets('spreading two fingers zooms, one finger does not', (t) async {
    await t.openCamera(device);
    await t.drag(viewfinder, const Offset(80, 0));
    await t.pump();
    expect(device.calls.where((c) => c.startsWith('zoom')), isEmpty);
    await t.spread(viewfinder, 3);
    final zooms = device.calls.where((c) => c.startsWith('zoom')).toList();
    expect(double.parse(zooms.last.split(' ').last), greaterThan(1.8));
    // The live figure is on a button.
    expect(find.text('1×'), findsOneWidget);
    expect(find.text('2×'), findsNothing);
  });

  testWidgets('the grid splits the picture in thirds', (t) async {
    await t.openCamera(device);
    await t.pressTip('Grid: off');
    final box = t.getRect(viewfinder);
    for (final (at, third) in [1 / 3, 2 / 3].indexed) {
      Rect line(Type divider) => t.getRect(
        find.descendant(
          of: find.byType(divider).at(at),
          matching: find.byType(DecoratedBox),
        ),
      );
      final down = line(VerticalDivider);
      final across = line(Divider);
      expect(down.center.dx, closeTo(box.left + box.width * third, 1));
      expect(down.height, box.height);
      expect(across.center.dy, closeTo(box.top + box.height * third, 1));
      expect(across.width, box.width);
    }
    // It does not get in the way of focusing.
    await t.tap(viewfinder);
    expect(device.calls, contains('focus 0.50 0.50'));
    await t.pump();
  });

  group('QR codes', () {
    testWidgets('a link can be opened, but only when asked', (t) async {
      await t.openCamera(device);
      await t.deviceSays(device, const QrSeen('https://example.org'));
      expect(find.text('https://example.org'), findsOneWidget);
      expect(device.calls.where((c) => c.startsWith('open')), isEmpty);
      await t.pressText('Open');
      expect(device.calls, contains('open https://example.org'));
    });

    testWidgets('says when nothing can open the link', (t) async {
      device.opens = false;
      await t.openCamera(device);
      await t.deviceSays(device, const QrSeen('geo:52.2,21.0'));
      await t.pressText('Open');
      expect(find.text('✕ Unopenable'), findsOneWidget);
    });

    testWidgets('plain text can be copied and dismissed', (t) async {
      String? copied;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      await t.openCamera(device);
      await t.deviceSays(device, const QrSeen('table 12'));
      expect(find.text('Open'), findsNothing);
      await t.pressText('Copy');
      expect(copied, 'table 12');
      expect(find.text('Copied'), findsOneWidget);
      await t.pressText('Dismiss');
      expect(find.text('table 12'), findsNothing);
    });
  });

  group('no picture', () {
    testWidgets('a refused camera explains and can be allowed', (t) async {
      device.allowed.clear();
      await t.openCamera(device, preview: false);
      expect(find.text('Camera'), findsOneWidget);
      await t.pressText('Allow');
      expect(device.calls, contains('appSettings'));

      // Back from Android's settings, where it was switched on.
      device.allowed.add(AppPermission.camera);
      t.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pump();
      await t.deviceSays(device, const PreviewChanged(portrait));
      expect(find.text('Camera'), findsNothing);
      expect(viewfinder, findsOneWidget);
    });

    testWidgets('a camera that will not start can be retried', (t) async {
      device.bindError = StateError('busy');
      await t.openCamera(device);
      expect(find.textContaining('busy'), findsOneWidget);
      device.bindError = null;
      await t.pressText('Retry');
      expect(viewfinder, findsOneWidget);
    });

    testWidgets('a phone without a camera says so', (t) async {
      device.bindError = const NoCameraException();
      await t.openCamera(device);
      expect(find.text('Missing'), findsOneWidget);
    });

    testWidgets('another app using the camera is named as the cause', (
      t,
    ) async {
      await t.openCamera(device);
      await t.deviceSays(device, const CameraStateChanged(CameraProblem.inUse));
      expect(find.text('Busy'), findsOneWidget);
      await t.deviceSays(device, const CameraStateChanged(null));
      expect(viewfinder, findsOneWidget);
    });
  });
}
