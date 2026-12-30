import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuhy_diagnostics/src/check.dart';
import 'package:kuhy_diagnostics/src/device.dart';

import 'fake_phone.dart';

void main() {
  useFakePhone();

  group('screen', () {
    testWidgets('every spot of the glass has to answer', (tester) async {
      await start(tester, Check.touch);
      expect(find.text('Left: 600'), findsOne);
      final finger = await tester.startGesture(const Offset(20, 20));
      for (var y = 20.0; y < 2400; y += 40) {
        for (var x = 20.0; x < 400; x += 40) {
          await finger.moveTo(Offset(x, y));
        }
        if (y == 60) {
          await tester.pump();
          expect(find.text('Left: 580'), findsOne);
        }
      }
      await finger.up();
      await tester.pumpAndSettle();
      await expectResult(tester, Check.touch, Outcome.passed, 'Spots: 600');
      expect(phone.named('ownEdges').map((call) => (call.arguments as Map)['on']), [true, false]);
    });

    testWidgets('dead spots are counted', (tester) async {
      await start(tester, Check.touch);
      await tester.tapAt(const Offset(20, 20));
      await tester.pump();
      await tap(tester, 'Broken');
      await expectResult(tester, Check.touch, Outcome.failed, 'Dead: 599');
    });

    testWidgets('five fingers at once', (tester) async {
      await start(tester, Check.fingers);
      final fingers = [
        for (var i = 0; i < 4; i++) await tester.startGesture(Offset(100.0 + 40 * i, 1000), pointer: 10 + i),
      ];
      await tester.pump();
      expect(find.text('4'), findsOne);
      final last = await tester.startGesture(const Offset(300, 1000), pointer: 20);
      await tester.pumpAndSettle();
      for (final finger in [...fingers, last]) {
        await finger.up();
      }
      await expectResult(tester, Check.fingers, Outcome.passed, 'Fingers: 5');
    });

    testWidgets('a glass that sees one finger fails', (tester) async {
      await start(tester, Check.fingers);
      await tester.tapAt(const Offset(200, 1000));
      await tap(tester, 'Broken');
      await expectResult(tester, Check.fingers, Outcome.failed, 'Fingers: 1');
    });

    testWidgets('colours one by one, then the question', (tester) async {
      await start(tester, Check.display);
      Future<void> showAll(String first) async {
        await tap(tester, first);
        for (var i = 0; i < 6; i++) {
          await tester.tapAt(const Offset(200, 1000));
          await tester.pumpAndSettle();
        }
      }

      await showAll('Start');
      await showAll('Again');
      await tap(tester, 'Yes');
      await expectResult(tester, Check.display, Outcome.passed, '');
      await again(tester, Check.display);
      await showAll('Start');
      await tap(tester, 'No');
      await expectResult(tester, Check.display, Outcome.failed, 'Stains');
    });
  });

  group('buttons', () {
    Future<void> screenOff(WidgetTester tester) => tester.binding.defaultBinaryMessenger
        .handlePlatformMessage(Device.screen.name, Device.screen.codec.encodeSuccessEnvelope(null), null);

    testWidgets('all three pressed', (tester) async {
      await start(tester, Check.buttons);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      expect(await tester.sendKeyEvent(LogicalKeyboardKey.audioVolumeUp), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.audioVolumeDown);
      await screenOff(tester);
      await tester.pumpAndSettle();
      await expectResult(tester, Check.buttons, Outcome.passed, 'All: 3');
    });

    testWidgets('the ones that never came are named', (tester) async {
      await start(tester, Check.buttons);
      await screenOff(tester);
      await tester.pumpAndSettle();
      await tap(tester, 'Broken');
      await expectResult(tester, Check.buttons, Outcome.failed, 'Unseen: volume +, volume −');
    });
  });
}
