import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_camera/app/camera_app.dart';
import 'package:suite_camera/core/device.dart';

import 'fake_device.dart';

/// A Pixel 6a held upright, in logical pixels.
const upright = Size(411, 914);

final Finder viewfinder = find.byKey(const Key('viewfinder'));

extension CameraTester on WidgetTester {
  /// Opens the app on [device], with a picture unless [preview] is false.
  Future<void> openCamera(
    FakeDevice device, {
    Size size = upright,
    double textScale = 1,
    Brightness brightness = Brightness.light,
    EdgeInsets bars = EdgeInsets.zero,
    bool preview = true,
  }) async {
    final padding = FakeViewPadding(
      left: bars.left,
      top: bars.top,
      right: bars.right,
      bottom: bars.bottom,
    );
    view
      ..physicalSize = size
      ..devicePixelRatio = 1
      ..padding = padding
      ..viewPadding = padding;
    platformDispatcher
      ..textScaleFactorTestValue = textScale
      ..platformBrightnessTestValue = brightness;
    addTearDown(() {
      view.reset();
      platformDispatcher.clearAllTestValues();
    });
    await pumpWidget(CameraApp(device: device));
    if (preview) {
      device.send(const PreviewChanged(portrait));
    }
    await pump();
    await pump();
  }

  /// Presses the button with this tooltip and lets the screen settle.
  Future<void> pressTip(String tooltip) async {
    await tap(find.byTooltip(tooltip));
    await settle();
  }

  Future<void> pressText(String text) async {
    await tap(find.text(text));
    await settle();
  }

  /// Long enough for routes, menus and toasts to finish moving. Spinners never
  /// stop, so pumpAndSettle would not return.
  Future<void> settle() async {
    await pump();
    await pump(const Duration(milliseconds: 500));
    await pump(const Duration(milliseconds: 500));
  }

  /// Picks [option] from the menu with this tooltip.
  Future<void> choose(String tooltip, String option) async {
    await pressTip(tooltip);
    await tap(find.text(option).last);
    await settle();
  }

  Future<void> deviceSays(FakeDevice device, DeviceEvent event) async {
    device.send(event);
    await pump();
    await pump();
  }

  /// Spreads two fingers on [target] until they are [factor] times as far.
  Future<void> spread(Finder target, double factor) async {
    final centre = getCenter(target);
    const half = Offset(40, 0);
    final left = await startGesture(centre - half);
    final right = await startGesture(centre + half);
    await pump();
    // The first move only settles that this is a pinch.
    for (final step in [1.5, factor]) {
      await left.moveTo(centre - half * step);
      await right.moveTo(centre + half * step);
      await pump();
    }
    await left.up();
    await right.up();
    await settle();
  }
}
