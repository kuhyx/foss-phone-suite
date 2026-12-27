import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _kotlin = 'android/app/src/main/kotlin/com/kuhy/camera/HiddenCamera.kt';

void main() {
  test(
    'the hidden screen shows the real photos, but no camera and no change',
    () {
      final source = File(_kotlin).readAsStringSync();
      final answered = [
        for (final names in RegExp(
          r'^ +("\w+"(?:, "\w+")*) ->',
          multiLine: true,
        ).allMatches(source))
          ...names[1]!.replaceAll('"', '').split(', '),
      ];
      expect(answered, [
        'launchKind',
        'granted',
        'request',
        'loadSettings',
        'freeBytes',
        'listMedia',
        'loadImage',
        'details',
        'bind',
        'setZoom',
        'setExposure',
        'focus',
        'setTorch',
        'setFlash',
        'setShutterKeys',
        'setLocation',
      ]);
      expect(source, contains('else -> throw Refused()'));
      // It only draws; and what reads the photos cannot write one.
      expect(source, contains('val preview = DrawnPreview('));
      expect(source, isNot(contains('MediaFiles(')));
      expect(source, isNot(contains('CameraEngine')));
    },
  );
}
