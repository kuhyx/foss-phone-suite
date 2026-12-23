import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_camera/core/device.dart';
import 'package:suite_camera/core/types.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import '../support/fake_device.dart';
import '../support/fake_videos.dart';
import '../support/pump.dart';

/// Opened by another app, or from the lock screen.
void main() {
  late FakeDevice device;
  setUp(() => device = FakeDevice());

  group('another app asks for a photo', () {
    setUp(() => device.launch = LaunchKind.imageCapture);

    testWidgets('the shot is returned only after "Use"', (t) async {
      await t.openCamera(device);
      // Shots taken for others are not mixed with one's own.
      expect(find.byTooltip('Last shot'), findsNothing);
      await t.pressTip('Take photo');
      expect(device.calls.last, 'keys false');
      expect(viewfinder, findsNothing);
      expect(find.byType(Image), findsOneWidget);
      await t.pressText('Use');
      expect(device.calls.last, startsWith('finish IMG_'));
    });

    testWidgets('"Retake" throws the shot away and goes on', (t) async {
      await t.openCamera(device);
      await t.pressTip('Take photo');
      await t.pressText('Retake');
      expect(device.calls, contains(startsWith('discard content://IMG_')));
      expect(device.calls.last, 'keys true');
      expect(viewfinder, findsOneWidget);
    });

    testWidgets('it can be cancelled before and after the shot', (t) async {
      await t.openCamera(device);
      await t.pressTip('Cancel');
      expect(device.calls.last, 'finish null');
      await t.pressTip('Take photo');
      await t.pressText('Cancel');
      expect(device.calls.sublist(device.calls.length - 2), [
        startsWith('discard'),
        'finish null',
      ]);
    });

    testWidgets('opening the camera meanwhile starts afresh', (t) async {
      device.media = [clip];
      await t.openCamera(device);
      await t.pressTip('Take photo');
      await t.deviceSays(device, const Relaunched(LaunchKind.normal));
      await t.settle();
      // Nobody waits for that shot any more.
      expect(device.calls, contains(startsWith('discard content://IMG_')));
      expect(find.text('Use'), findsNothing);
      expect(viewfinder, findsOneWidget);
      expect(find.byTooltip('Last shot'), findsOneWidget);
      expect(device.binds.last.scanQr, isTrue);
    });

    testWidgets('a photo that cannot be shown says so', (t) async {
      device.unreadable = true;
      await t.openCamera(device);
      await t.pressTip('Take photo');
      expect(find.text('Cannot show this file'), findsOneWidget);
    });
  });

  testWidgets('another app asks for a video and gets to see it', (t) async {
    final videos = FakeVideos();
    VideoPlayerPlatform.instance = videos;
    device
      ..launch = LaunchKind.videoCapture
      ..allowed.add(AppPermission.microphone);
    await t.openCamera(device);
    await t.pressTip('Start recording');
    await t.pressTip('Stop recording');
    await t.deviceSays(
      device,
      const RecordingFinished(
        item: MediaItem(
          uri: 'file:///cache/review/VID%201.mp4',
          name: 'VID 1.mp4',
          isVideo: true,
        ),
      ),
    );
    await t.settle();
    expect(videos.sources.single.sourceType, DataSourceType.file);
    expect(find.text('0:00 / 1:05'), findsOneWidget);
    await t.pressTip('Play');
    expect(videos.calls.last, 'play');
    await t.pressText('Use');
    expect(device.calls.last, 'finish VID 1.mp4');
  });

  group('from the lock screen', () {
    setUp(() {
      device
        ..launch = LaunchKind.secure
        ..media = [clip, photo];
    });

    testWidgets('only shots of this session can be seen', (t) async {
      await t.openCamera(device);
      expect(find.byTooltip('Last shot'), findsNothing);
      await t.pressTip('Take photo');
      await t.pressTip('Last shot');
      expect(find.text('1 of 1'), findsOneWidget);
      expect(find.byTooltip('Share'), findsNothing);
      expect(find.byTooltip('Delete'), findsOneWidget);
      expect(device.calls, isNot(contains('list')));
    });

    testWidgets('a scanned link is shown but does not open', (t) async {
      await t.openCamera(device);
      await t.deviceSays(device, const QrSeen('https://example.org'));
      expect(find.text('https://example.org'), findsOneWidget);
      expect(find.text('Open'), findsNothing);
      expect(find.text('Copy'), findsOneWidget);
    });
  });
}
