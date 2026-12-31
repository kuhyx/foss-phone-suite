import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_camera/core/types.dart';
import 'package:video_player/video_player.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import '../support/fake_device.dart';
import '../support/fake_videos.dart';
import '../support/pump.dart';

const _second = MediaItem(
  uri: 'content://3',
  name: 'IMG_3.jpg',
  isVideo: false,
);

void main() {
  late FakeDevice device;
  late FakeVideos videos;
  setUp(() {
    device = FakeDevice()..media = [photo, clip];
    VideoPlayerPlatform.instance = videos = FakeVideos();
  });

  Future<void> openViewer(WidgetTester t) async {
    await t.openCamera(device);
    await t.pressTip('Gallery');
  }

  Future<void> swipe(WidgetTester t) async {
    await t.drag(find.byType(PageView), const Offset(-300, 0));
    await t.settle();
  }

  double scale(WidgetTester t) => t
      .widget<InteractiveViewer>(find.byType(InteractiveViewer))
      .transformationController!
      .value
      .getMaxScaleOnAxis();

  group('paging', () {
    testWidgets('waits for the list, then shows the newest', (t) async {
      await t.openCamera(device);
      device.listGate = Completer();
      await t.pressTip('Gallery');
      expect(find.byType(AppProgress), findsOneWidget);
      expect(find.byTooltip('Delete'), findsNothing);
      device.listGate!.complete();
      await t.settle();
      expect(find.text('1 of 2'), findsOneWidget);
      expect(find.bySemanticsLabel('IMG_1.jpg'), findsOneWidget);
    });

    testWidgets('a swipe shows the next one', (t) async {
      await openViewer(t);
      await swipe(t);
      expect(find.text('2 of 2'), findsOneWidget);
      expect(find.byTooltip('Play'), findsOneWidget);
    });

    testWidgets('files deleted elsewhere leave a hint', (t) async {
      await t.openCamera(device);
      device.media = [];
      await t.pressTip('Gallery');
      expect(find.text('Empty'), findsOneWidget);
      expect(find.byTooltip('Share'), findsNothing);
      expect(find.byTooltip('Delete'), findsNothing);
    });

    testWidgets('a zoomed photo moves instead of turning the page', (t) async {
      await openViewer(t);
      await t.spread(find.byType(InteractiveViewer), 3);
      await swipe(t);
      expect(find.text('1 of 2'), findsOneWidget);
      await t.spread(find.byType(InteractiveViewer), 0.2);
      await swipe(t);
      expect(find.text('2 of 2'), findsOneWidget);
    });

    testWidgets('a pinch with a still thumb zooms, too', (t) async {
      await openViewer(t);
      final centre = t.getCenter(find.byType(InteractiveViewer));
      final thumb = await t.startGesture(centre - const Offset(50, 0));
      final finger = await t.startGesture(centre + const Offset(50, 0));
      await t.pump();
      for (var step = 0; step < 30; step++) {
        await finger.moveBy(const Offset(4, 0));
        await t.pump();
      }
      await finger.up();
      await thumb.up();
      await t.settle();
      expect(scale(t), greaterThan(1.5));
      expect(find.text('1 of 2'), findsOneWidget);
    });

    testWidgets('a quick pinch back to full size allows swiping', (t) async {
      await openViewer(t);
      final viewer = find.byType(InteractiveViewer);
      await t.spread(viewer, 2);
      final centre = t.getCenter(viewer);
      final left = await t.startGesture(centre - const Offset(150, 0));
      final right = await t.startGesture(centre + const Offset(150, 0));
      await t.pump();
      // Lifted just above full size while still closing fast; the photo then
      // glides the rest.
      for (var step = 1; step <= 7; step++) {
        final at = Offset(150 - step * 10, 0);
        final when = Duration(milliseconds: step * 5);
        await left.moveTo(centre - at, timeStamp: when);
        await right.moveTo(centre + at, timeStamp: when);
        await t.pump(const Duration(milliseconds: 5));
      }
      await left.up(timeStamp: const Duration(milliseconds: 36));
      await right.up(timeStamp: const Duration(milliseconds: 36));
      for (var frame = 0; frame < 30; frame++) {
        await t.pump(const Duration(milliseconds: 16));
      }
      expect(scale(t), lessThanOrEqualTo(1.01));
      await swipe(t);
      expect(find.text('2 of 2'), findsOneWidget);
    });

    testWidgets('fingers Android takes away do not lock swiping', (t) async {
      await openViewer(t);
      final centre = t.getCenter(find.byType(InteractiveViewer));
      final left = await t.startGesture(centre - const Offset(50, 0));
      final right = await t.startGesture(centre + const Offset(50, 0));
      await t.pump();
      await left.cancel();
      await right.cancel();
      await t.pump();
      await swipe(t);
      expect(find.text('2 of 2'), findsOneWidget);
    });

    testWidgets('the volume keys take photos again afterwards', (t) async {
      await openViewer(t);
      expect(device.calls, contains('keys false'));
      await t.binding.handlePopRoute();
      await t.settle();
      expect(device.calls.last, 'keys true');
      expect(viewfinder, findsOneWidget);
    });
  });

  group('actions', () {
    testWidgets('shares the file shown', (t) async {
      await openViewer(t);
      await swipe(t);
      await t.pressTip('Share');
      expect(device.calls.last, 'share content://2');
    });

    testWidgets('a deleted file makes room for the next', (t) async {
      device.media = [photo, _second, clip];
      await openViewer(t);
      await t.pressTip('Delete');
      expect(device.calls, contains('delete content://1'));
      expect(find.text('1 of 2'), findsOneWidget);
      expect(find.bySemanticsLabel('IMG_3.jpg'), findsOneWidget);
    });

    testWidgets("refusing in Android's dialog keeps the file", (t) async {
      device.deletes = false;
      await openViewer(t);
      await t.pressTip('Delete');
      expect(find.text('1 of 2'), findsOneWidget);
      expect(find.bySemanticsLabel('IMG_1.jpg'), findsOneWidget);
    });

    testWidgets('deleting at the end goes back one', (t) async {
      await openViewer(t);
      await swipe(t);
      await t.pressTip('Delete');
      expect(device.calls, contains('delete content://2'));
      expect(find.text('1 of 1'), findsOneWidget);
      expect(find.bySemanticsLabel('IMG_1.jpg'), findsOneWidget);
    });

    testWidgets('deleting the only file returns to the camera', (t) async {
      device.media = [photo];
      await openViewer(t);
      await t.pressTip('Delete');
      await t.settle();
      expect(viewfinder, findsOneWidget);
      expect(find.byTooltip('Gallery'), findsNothing);
      expect(device.calls.last, 'keys true');
    });
  });

  group('details', () {
    MediaDetails details({bool hasLocation = false, Duration? duration}) =>
        MediaDetails(
          width: 4000,
          height: 3000,
          bytes: 2500000,
          takenAt: DateTime(2026, 12, 23, 9, 5),
          hasLocation: hasLocation,
          duration: duration,
        );

    testWidgets('of a photo', (t) async {
      device.mediaDetails = details();
      await openViewer(t);
      await t.pressTip('Details');
      expect(
        find.text(
          'IMG_1.jpg\n2026-12-23 09:05\n4000 × 3000\n2.5 MB\n✕ Location\n'
          'DCIM/Camera',
        ),
        findsOneWidget,
      );
      await t.pressText('Close');
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('1 of 2'), findsOneWidget);
    });

    testWidgets('tell that a photo carries its place', (t) async {
      device.mediaDetails = details(hasLocation: true);
      await openViewer(t);
      await t.pressTip('Details');
      expect(find.textContaining('✓ Location'), findsOneWidget);
    });

    testWidgets('of a video have its length', (t) async {
      device.mediaDetails = details(duration: const Duration(seconds: 65));
      await openViewer(t);
      await swipe(t);
      await t.pressTip('Details');
      expect(find.textContaining('VID_2.mp4'), findsOneWidget);
      expect(find.textContaining('Length 1:05'), findsOneWidget);
      expect(find.textContaining('location'), findsNothing);
    });

    testWidgets('that cannot be read say so', (t) async {
      device.mediaDetails = null;
      await openViewer(t);
      await t.pressTip('Details');
      expect(find.text('Unavailable'), findsOne);
      expect(find.byType(AlertDialog), findsNothing);
    });
  });

  group('a video', () {
    testWidgets('plays, pauses and jumps', (t) async {
      await openViewer(t);
      await swipe(t);
      expect(videos.sources.single.sourceType, DataSourceType.contentUri);
      expect(find.text('0:00 / 1:05'), findsOneWidget);
      await t.pressTip('Play');
      expect(videos.calls.last, 'play');
      await t.pressTip('Pause');
      expect(videos.calls.last, 'pause');
      final bar = t.getRect(find.byType(VideoProgressIndicator));
      expect(bar.height, greaterThanOrEqualTo(48));
      await t.tapAt(bar.center - const Offset(0, 20));
      await t.settle();
      expect(videos.calls, contains('seek 32'));
      expect(find.text('0:32 / 1:05'), findsOneWidget);
    });

    testWidgets('that cannot be opened says so', (t) async {
      videos.broken = true;
      await openViewer(t);
      await swipe(t);
      expect(find.text('Unplayable'), findsOneWidget);
      expect(find.byTooltip('Play'), findsNothing);
    });

    testWidgets('stops when swiped away or closed', (t) async {
      device.media = [clip, photo];
      await openViewer(t);
      expect(videos.open, hasLength(1));
      await swipe(t);
      expect(videos.open, isEmpty);
      await t.drag(find.byType(PageView), const Offset(300, 0));
      await t.settle();
      expect(videos.open, hasLength(1));
      await t.binding.handlePopRoute();
      await t.settle();
      expect(videos.open, isEmpty);
    });
  });
}
