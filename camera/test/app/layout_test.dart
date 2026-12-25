import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_camera/core/device.dart';
import 'package:suite_camera/core/types.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import '../support/fake_device.dart';
import '../support/fake_videos.dart';
import '../support/pump.dart';

const Map<String, Size> _screens = {
  'upright': upright,
  'sideways': Size(914, 411),
  'small': Size(320, 568),
  'small, sideways': Size(568, 320),
};

/// Every screen has to work on small phones, turned sideways and with large
/// text. A layout that does not fit throws, which fails the test by itself.
void main() {
  late FakeDevice device;
  setUp(() {
    device = FakeDevice()..media = [photo, clip];
    VideoPlayerPlatform.instance = FakeVideos();
  });

  void canPress(WidgetTester t, Finder button) {
    expect(button.hitTestable(), findsOneWidget);
    final screen = Offset.zero & t.view.physicalSize;
    expect(screen.expandToInclude(t.getRect(button)), screen);
  }

  for (final MapEntry(key: name, value: size) in _screens.entries) {
    for (final textScale in [1.0, 2.0]) {
      group('$name, text x$textScale:', () {
        Future<void> open(WidgetTester t, {bool preview = true}) =>
            t.openCamera(
              device,
              size: size,
              textScale: textScale,
              preview: preview,
            );

        testWidgets('photo with everything shown', (t) async {
          await open(t);
          await t.tapAt(t.getRect(viewfinder).topCenter + const Offset(0, 9));
          await t.settle();
          expect(find.byType(Slider), findsOneWidget);
          await t.deviceSays(device, const QrSeen('https://example.org/long'));
          canPress(t, find.byTooltip('Take photo'));
          canPress(t, find.byTooltip('Last shot'));
          canPress(t, find.byTooltip('Switch camera'));
          canPress(t, find.byTooltip('Flash: auto'));
          expect(t.getSize(viewfinder).shortestSide, greaterThan(100));
          await t.pressText('Video');
          expect(find.byTooltip('Start recording'), findsOneWidget);
        });

        testWidgets('recording', (t) async {
          device
            ..launch = LaunchKind.video
            ..allowed.add(AppPermission.microphone);
          await open(t);
          await t.pressTip('Start recording');
          canPress(t, find.byTooltip('Stop recording'));
          canPress(t, find.byTooltip('Pause'));
          expect(find.text('0:00'), findsOneWidget);
        });

        testWidgets('review', (t) async {
          device.launch = LaunchKind.imageCapture;
          await open(t);
          await t.pressTip('Take photo');
          canPress(t, find.text('Use'));
          canPress(t, find.text('Retake'));
          canPress(t, find.text('Cancel'));
        });

        testWidgets('viewer', (t) async {
          await open(t);
          await t.pressTip('Last shot');
          canPress(t, find.byTooltip('Share'));
          canPress(t, find.byTooltip('Delete'));
          await t.pressTip('Details');
          canPress(t, find.text('Close'));
          await t.pressText('Close');
          await t.drag(find.byType(PageView), Offset(-size.width * 0.7, 0));
          await t.settle();
          canPress(t, find.byTooltip('Play'));
        });

        testWidgets('no camera access', (t) async {
          device.allowed.clear();
          await open(t, preview: false);
          await t.ensureVisible(find.text('Allow'));
          await t.pump();
          canPress(t, find.text('Allow'));
        });
      });
    }
  }

  for (final size in [upright, const Size(914, 411)]) {
    testWidgets('the shutter stays in place at ${size.width.round()} wide', (
      t,
    ) async {
      device
        ..media = []
        ..allowed.add(AppPermission.microphone);
      await t.openCamera(device, size: size);
      final place = t.getCenter(find.byTooltip('Take photo'));
      if (size == upright) expect(place.dx, size.width / 2);
      await t.pressTip('Take photo');
      expect(find.byTooltip('Last shot'), findsOneWidget);
      expect(t.getCenter(find.byTooltip('Take photo')), place);
      await t.pressText('Video');
      await t.pressTip('Start recording');
      expect(t.getCenter(find.byTooltip('Stop recording')), place);
    });
  }

  testWidgets('the last shot is as big as every icon button', (t) async {
    await t.openCamera(device);
    Size button(String tip) => t.getSize(
      find.ancestor(of: find.byTooltip(tip), matching: find.byType(IconButton)),
    );
    expect(button('Last shot'), const Size.square(48));
    expect(button('Last shot'), button('Switch camera'));
  });

  testWidgets('nothing hides behind the system bars', (t) async {
    const bars = EdgeInsets.only(top: 50, bottom: 48);
    await t.openCamera(device, bars: bars);
    final free = bars.deflateRect(Offset.zero & upright);
    for (final tip in ['Flash: auto', 'Take photo', 'Last shot']) {
      expect(free.expandToInclude(t.getRect(find.byTooltip(tip))), free);
    }
    await t.pressTip('Last shot');
    await t.drag(find.byType(PageView), const Offset(-300, 0));
    await t.settle();
    for (final tip in ['Share', 'Play']) {
      expect(free.expandToInclude(t.getRect(find.byTooltip(tip))), free);
    }
  });

  for (final brightness in Brightness.values) {
    testWidgets('on a ${brightness.name} phone the viewfinder is dark and the '
        'viewer follows the phone', (t) async {
      await t.openCamera(device, brightness: brightness);
      Color background() => t
          .widget<Material>(
            find
                .descendant(
                  of: find.byType(Scaffold).last,
                  matching: find.byType(Material),
                )
                .first,
          )
          .color!;
      expect(background(), Colors.black);
      expect(
        SystemChrome.latestStyle?.statusBarIconBrightness,
        Brightness.light,
      );
      await t.pressTip('Last shot');
      expect(ThemeData.estimateBrightnessForColor(background()), brightness);
    });
  }

  group('buttons are large enough and have a name', () {
    Future<void> check(WidgetTester t) async {
      await expectLater(t, meetsGuideline(androidTapTargetGuideline));
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
    }

    testWidgets('for photos', (t) async {
      await t.openCamera(device);
      await t.tap(viewfinder);
      await t.deviceSays(device, const QrSeen('https://example.org'));
      await check(t);
    });

    testWidgets('for videos', (t) async {
      device
        ..launch = LaunchKind.video
        ..allowed.add(AppPermission.microphone);
      await t.openCamera(device);
      await check(t);
      await t.pressTip('Start recording');
      await check(t);
    });

    testWidgets('in the review', (t) async {
      device.launch = LaunchKind.imageCapture;
      await t.openCamera(device);
      await t.pressTip('Take photo');
      await check(t);
    });

    testWidgets('in the viewer', (t) async {
      await t.openCamera(device);
      await t.pressTip('Last shot');
      await check(t);
      await t.drag(find.byType(PageView), const Offset(-300, 0));
      await t.settle();
      await check(t);
    });

    testWidgets('when the camera is refused', (t) async {
      device.allowed.clear();
      await t.openCamera(device, preview: false);
      await check(t);
    });
  });
}
