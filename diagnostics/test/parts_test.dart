import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuhy_diagnostics/src/check.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_kit/suite_kit.dart';

import 'fake_phone.dart';

void main() {
  useFakePhone();

  group('light and proximity', () {
    /// Lets the page read both sensors a few times.
    Future<void> watch(WidgetTester tester) async {
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    void cover() {
      phone.sensors['proximity'] = [
        [0],
      ];
      phone.sensors['light'] = [
        [2],
      ];
    }

    testWidgets('a hand comes and goes', (tester) async {
      await start(tester, Check.light);
      await watch(tester);
      expect(find.text('Hand is near'), findsOne);
      cover();
      await watch(tester);
      await tester.pumpAndSettle();
      await expectResult(tester, Check.light, Outcome.passed, 'Feels the hand, light from 2 to 300 lx');
    });

    testWidgets('a phone with a light sensor only', (tester) async {
      phone.sensors['proximity'] = null;
      await start(tester, Check.light);
      await watch(tester);
      expect(find.text('Hand is near'), findsNothing);
      cover();
      phone.sensors['proximity'] = null;
      await watch(tester);
      await tester.pumpAndSettle();
      await expectResult(tester, Check.light, Outcome.passed, 'light from 2 to 300 lx');
    });

    testWidgets('a phone with neither', (tester) async {
      phone.sensors
        ..['proximity'] = null
        ..['light'] = null;
      await start(tester, Check.light);
      await watch(tester);
      await tester.pumpAndSettle();
      await expectResult(tester, Check.light, Outcome.absent, absent);
    });

    testWidgets('sensors that never notice the hand fail', (tester) async {
      await start(tester, Check.light);
      await watch(tester);
      await tester.tap(find.text('It does not work'));
      await watch(tester);
      await expectResult(
        tester,
        Check.light,
        Outcome.failed,
        'Not seen: hand is near, gets darker under the hand',
      );
    });
  });

  group('cameras', () {
    List<String> photos() => [
      for (final file in phone.cache.listSync())
        if (file.path.contains('photo')) file.path,
    ];

    Future<void> take(WidgetTester tester) async {
      await tap(tester, 'Take a photo');
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(photos(), hasLength(1));
    }

    testWidgets('a photo to judge, gone afterwards', (tester) async {
      await start(tester, Check.rearCamera);
      expect(tester.widget<Texture>(find.byType(Texture)).textureId, 1);
      await take(tester);
      await tap(tester, 'Take another');
      expect(photos(), isEmpty);
      await take(tester);
      await tap(tester, 'Yes');
      await expectResult(tester, Check.rearCamera, Outcome.passed, '');
      expect(photos(), isEmpty);
      expect((phone.named('openCamera').single.arguments as Map)['front'], isFalse);
      expect(phone.named('closeCamera'), hasLength(1));
    });

    testWidgets('leaving while the photo is taken deletes it too', (tester) async {
      await start(tester, Check.frontCamera);
      expect((phone.named('openCamera').single.arguments as Map)['front'], isTrue);
      await tester.tap(find.text('Take a photo'));
      await tester.pump();
      await tap(tester, 'Skip');
      await tester.pump(const Duration(seconds: 2));
      expect(phone.named('takePhoto'), hasLength(1));
      expect(photos(), isEmpty);
    });

    testWidgets('no permission or no camera', (tester) async {
      phone.granted.clear();
      await start(tester, Check.frontCamera);
      await expectResult(tester, Check.frontCamera, Outcome.untested, 'Needs the camera permission');
      phone.granted.add(SuitePermission.camera);
      phone.broken['openCamera'] = PlatformException(code: 'absent');
      await tap(tester, Check.frontCamera.title);
      await expectResult(tester, Check.frontCamera, Outcome.absent, absent);
    });
  });

  group('fingerprint', () {
    testWidgets('a known finger passes', (tester) async {
      await start(tester, Check.fingerprint);
      await expectResult(tester, Check.fingerprint, Outcome.passed, 'Knows the finger');
    });

    testWidgets('a cancelled question can be asked again', (tester) async {
      phone.knowsFinger = false;
      await start(tester, Check.fingerprint);
      await tap(tester, 'Try again');
      expect(phone.named('fingerprint'), hasLength(2));
      await tap(tester, 'It does not work');
      await expectResult(tester, Check.fingerprint, Outcome.failed, 'Does not know the finger');
    });

    testWidgets('no saved finger, or no sensor', (tester) async {
      phone.broken['fingerprint'] = PlatformException(code: 'empty', message: 'No finger is saved');
      await start(tester, Check.fingerprint);
      await expectResult(tester, Check.fingerprint, Outcome.untested, 'No finger is saved');
      phone.broken['fingerprint'] = PlatformException(code: 'absent');
      await tap(tester, Check.fingerprint.title);
      await expectResult(tester, Check.fingerprint, Outcome.absent, absent);
    });
  });

  testWidgets('charging port waits for the cable', (tester) async {
    await start(tester, Check.charging);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Power arrives'), findsOne);
    phone.battery['plugged'] = true;
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    await expectResult(tester, Check.charging, Outcome.passed, 'Power arrives');
  });
}
