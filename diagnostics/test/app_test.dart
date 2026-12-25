import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuhy_diagnostics/src/check.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_phone.dart';

void main() {
  useFakePhone();

  group('list', () {
    for (final (size, letters) in [
      (const Size(411, 914), 1.0),
      (const Size(411, 914), 1.5),
      (const Size(360, 640), 1.0),
    ]) {
      testWidgets('every row is 48 high or more and can be reached: $size, letters x $letters', (
        tester,
      ) async {
        // Every kind of result at once makes the longest status.
        phone.broken['battery'] = PlatformException(code: 'failed', message: 'It is on fire');
        phone.radios['nfc'] = 'absent';
        await open(tester);
        tester.view.physicalSize = size;
        // The bars of the system.
        tester.view.padding = const FakeViewPadding(top: 50, bottom: 24);
        tester.platformDispatcher.textScaleFactorTestValue = letters;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        Future<void> expectAll() async {
          await tester.pumpAndSettle();
          for (final check in Check.values) {
            expect(tester.getSize(row(check)).height, greaterThanOrEqualTo(48), reason: check.title);
            await tester.ensureVisible(row(check));
            await tester.pumpAndSettle();
            expect(row(check).hitTestable(), findsOne, reason: check.title);
          }
          // Back to the top, where the summary and the buttons are.
          tester.state<ScrollableState>(find.byType(Scrollable).first).position.jumpTo(0);
          await tester.pumpAndSettle();
        }

        await expectAll();
        await tap(tester, 'Include tests that need your help');
        await tap(tester, 'Start 13 tests');
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        expect(find.text('12 untested, 11 passed, 1 failed, 1 not there'), findsOne);
        await tap(tester, 'Include tests that need your help');
        expect(find.text('Test again (25)'), findsOne);
        await expectAll();
      });
    }

    testWidgets('a window too low for all rows scrolls', (tester) async {
      await open(tester);
      tester.view.physicalSize = const Size(411, 400);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(row(Check.mobile), 50, scrollable: find.byType(Scrollable).first);
      expect(row(Check.mobile).hitTestable(), findsOne);
    });

    testWidgets('leaves out loud checks and those that need the user, also after a restart', (tester) async {
      await open(tester);
      await tap(tester, 'Include loud tests');
      expect(find.text('Start 23 tests'), findsOne);
      await tap(tester, 'Include tests that need your help');
      await tester.pumpWidget(const SizedBox());
      await open(tester);
      await tap(tester, 'Start 12 tests');
      expect(find.text('13 untested, 12 passed'), findsOne);
      expect(phone.named('play'), isEmpty);
      expect(find.text('Test again (12)'), findsOne);
      expect(find.textContaining('Test the rest'), findsNothing);

      // A check that is left out still runs when it is tapped.
      await tap(tester, Check.speakers.title);
      await expectResult(tester, Check.speakers, Outcome.passed, 'The microphone hears both');
      await tap(tester, 'Include loud tests');
      expect(find.text('Test again (13)'), findsOne);
    });

    testWidgets('runs what needs no hands, then opens the first page; back ends the run', (tester) async {
      await open(tester);
      expect(find.textContaining('Lay the phone on a table'), findsOne);
      expect(find.byTooltip('Share report'), findsNothing);
      await tap(tester, 'Start 25 tests');
      expect(find.text(Check.touch.hint!), findsOne);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('12 untested, 13 passed'), findsOne);
      await expectResult(
        tester,
        Check.battery,
        Outcome.passed,
        'Holds about 4200 of 4400 mAh (95 %), charged 120 times, 30\u00a0°C',
      );
      await expectResult(tester, Check.vibration, Outcome.passed, 'The motion sensor feels it');
      await expectResult(tester, Check.speakers, Outcome.passed, 'The microphone hears both');
      await expectResult(tester, Check.mobile, Outcome.passed, 'The SIM card answers');
      await expectResult(tester, Check.touch, Outcome.untested, '');
      expect(phone.volume, 0.2);
      expect(find.text('Test again (25)'), findsOne);

      // Only what is left runs, and a skipped page moves on to the next.
      phone.calls.clear();
      await tap(tester, 'Test the rest (12)');
      await tap(tester, 'The rest does not answer');
      await tap(tester, 'Skip');
      expect(find.text(Check.display.hint!), findsOne);
      expect(phone.named('battery'), isEmpty);
    });

    testWidgets('stop ends the run after the check that runs', (tester) async {
      await open(tester);
      await tester.tap(find.text('Start 25 tests'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Testing: Motion sensor. Let the phone lie still.'), findsOne);
      await tap(tester, 'Stop');
      expect(find.text('22 untested, 3 passed'), findsOne);
      await expectResult(tester, Check.gyroscope, Outcome.untested, '');
    });

    testWidgets('a missing part is no failure, a refusing one is', (tester) async {
      phone.broken['vibrate'] = PlatformException(code: 'absent');
      phone.broken['battery'] = PlatformException(code: 'failed', message: 'It is on fire');
      await start(tester, Check.vibration);
      await expectResult(tester, Check.vibration, Outcome.absent, absent);
      await tap(tester, Check.battery.title);
      await expectResult(tester, Check.battery, Outcome.failed, 'It is on fire');
      expect(find.text('23 untested, 1 failed, 1 not there'), findsOne);
    });

    testWidgets('a run ends with the reason of every failure, which can be read again', (tester) async {
      phone.broken['battery'] = PlatformException(code: 'failed', message: 'It is on fire');
      phone.broken['vibrate'] = PlatformException(code: 'failed', message: 'The motor is gone');
      await open(tester);
      await tap(tester, 'Include tests that need your help');
      await tap(tester, 'Start 13 tests');
      final sheet = find.byType(BottomSheet);
      Future<void> expectReasons(List<String> reasons) async {
        final texts = tester.widgetList<Text>(find.descendant(of: sheet, matching: find.byType(Text)));
        expect(texts.map((text) => text.data), [...reasons, 'Test again']);
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
      }

      const battery = ['Battery', 'Failed', 'It is on fire'];
      const vibration = ['Vibration', 'Failed', 'The motor is gone'];
      await expectReasons([...battery, ...vibration]);
      expect(sheet, findsNothing);
      await tap(tester, 'Why failed?');
      phone.broken.remove('battery');
      phone.calls.clear();
      await tap(tester, 'Test again');
      expect(phone.named('radio'), isEmpty);
      await expectReasons(vibration);

      phone.broken.clear();
      await tap(tester, 'Test the rest (1)');
      await expectReasons(['Vibration', 'Passed', 'The motion sensor feels it']);
      expect(find.text('Why failed?'), findsNothing);
    });

    testWidgets('speakers need the microphone to listen', (tester) async {
      phone.granted.clear();
      await start(tester, Check.speakers);
      await expectResult(tester, Check.speakers, Outcome.untested, 'Needs the microphone permission');
      expect(phone.named('play'), isEmpty);
    });

    testWidgets('results are still there after a restart, until they are cleared', (tester) async {
      await start(tester, Check.wifi);
      await tester.pumpWidget(const SizedBox());
      await open(tester);
      await expectResult(tester, Check.wifi, Outcome.passed, 'Works');
      Future<void> clear(String answer) async {
        await tester.tap(find.byTooltip('Clear results'));
        await tester.pumpAndSettle();
        await tap(tester, answer);
      }

      await clear('Cancel');
      await expectResult(tester, Check.wifi, Outcome.passed, 'Works');
      await clear('Clear');
      await expectResult(tester, Check.wifi, Outcome.untested, '');
      expect(find.text('Start 25 tests'), findsOne);
    });

    testWidgets('the report is a text file for other apps', (tester) async {
      await start(tester, Check.wifi);
      await expectResult(tester, Check.wifi, Outcome.passed, 'Works');
      await tester.tap(find.byTooltip('Share report'));
      await tester.pumpAndSettle();
      final MethodCall(:method, :arguments) = phone.system.last;
      expect(method, 'shareFiles');
      expect((arguments as Map)['mime'], 'text/plain');
      final text = File((arguments['paths'] as List).single as String).readAsStringSync();
      expect(
        text,
        startsWith('Diagnostics report\nGoogle Pixel 6a, Android 17, security patch 2026-12-05\n'),
      );
      expect(text, contains('\nPassed     Wi-Fi: Works\n'));
      expect(text, contains('\nUntested   Battery\n'));
    });
  });
}
