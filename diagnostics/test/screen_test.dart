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
      expect(find.text('600 spots left'), findsOne);
      final finger = await tester.startGesture(const Offset(20, 20));
      for (var y = 20.0; y < 2400; y += 40) {
        for (var x = 20.0; x < 400; x += 40) {
          await finger.moveTo(Offset(x, y));
        }
        if (y == 60) {
          await tester.pump();
          expect(find.text('580 spots left'), findsOne);
        }
      }
      await finger.up();
      await tester.pumpAndSettle();
      await expectResult(tester, Check.touch, Outcome.passed, 'All 600 spots answer');
      expect(phone.named('ownEdges').map((call) => (call.arguments as Map)['on']), [true, false]);
    });

    testWidgets('dead spots are counted', (tester) async {
      await start(tester, Check.touch);
      await tester.tapAt(const Offset(20, 20));
      await tester.pump();
      await tap(tester, 'The rest does not answer');
      await expectResult(tester, Check.touch, Outcome.failed, '599 spots do not answer');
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
      await expectResult(tester, Check.fingers, Outcome.passed, 'Tells five fingers apart');
    });

    testWidgets('a glass that sees one finger fails', (tester) async {
      await start(tester, Check.fingers);
      await tester.tapAt(const Offset(200, 1000));
      await tap(tester, 'It does not see more');
      await expectResult(tester, Check.fingers, Outcome.failed, 'Tells only 1 fingers apart');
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
      await showAll('Show them again');
      await tap(tester, 'Yes');
      await expectResult(tester, Check.display, Outcome.passed, '');
      await again(tester, Check.display);
      await showAll('Start');
      await tap(tester, 'No');
      await expectResult(tester, Check.display, Outcome.failed, 'Dots, lines or stains');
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
      await expectResult(tester, Check.buttons, Outcome.passed, 'Volume up, volume down and power');
    });

    testWidgets('the ones that never came are named', (tester) async {
      await start(tester, Check.buttons);
      await screenOff(tester);
      await tester.pumpAndSettle();
      await tap(tester, 'It does not work');
      await expectResult(tester, Check.buttons, Outcome.failed, 'Not seen: volume up, volume down');
    });
  });
}
