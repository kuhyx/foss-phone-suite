// WCAG 2.2 level AAA on every screen and state of the app.
import 'package:design_system/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_camera/core/device.dart';
import 'package:suite_camera/core/types.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import '../support/fake_device.dart';
import '../support/fake_videos.dart';
import '../support/pump.dart';

void main() {
  late FakeDevice device;
  setUp(() {
    device = FakeDevice()..media = [photo, clip];
    VideoPlayerPlatform.instance = FakeVideos();
  });

  testWidgets('the viewfinder: photo, a menu, video and a recording', (
    t,
  ) async {
    await t.openCamera(device);
    await expectWcagAaa(t);
    await t.tap(viewfinder);
    await t.settle();
    await expectWcagAaa(t);
    await t.pressTip('Aspect');
    await expectWcagAaa(t);
    await t.openCamera(device);
    await t.pressText('Video');
    await expectWcagAaa(t);
    await t.pressTip('Record');
    await t.deviceSays(
      device,
      const RecordingProgress(Duration(seconds: 65), paused: false),
    );
    await expectWcagAaa(t);
  });

  testWidgets('a code that was seen', (t) async {
    await t.openCamera(device);
    await t.deviceSays(device, const QrSeen('https://example.org/long'));
    await expectWcagAaa(t);
  });

  testWidgets('no permission, and a camera that failed', (t) async {
    await t.openCamera(FakeDevice()..allowed.clear(), preview: false);
    await t.settle();
    await expectWcagAaa(t);
    await t.pumpWidget(const SizedBox());
    await t.openCamera(
      FakeDevice()..bindError = StateError('no camera'),
      preview: false,
    );
    await t.settle();
    await expectWcagAaa(t);
  });

  testWidgets('a photo to use or to take again', (t) async {
    device.launch = LaunchKind.imageCapture;
    await t.openCamera(device);
    await t.pressTip('Shoot');
    await expectWcagAaa(t);
  });

  testWidgets('the gallery, its details and the delete question', (t) async {
    await t.openCamera(device);
    await t.pressTip('Gallery');
    await expectWcagAaa(t);
    await t.pressTip('Details');
    await expectWcagAaa(t);
    await t.pressText('Close');
    await t.pressTip('Delete');
    await expectWcagAaa(t);
    await t.openCamera(device);
    await t.drag(find.byType(PageView), const Offset(-300, 0));
    await t.settle();
    await expectWcagAaa(t);
  });
}
