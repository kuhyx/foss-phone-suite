import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuhy_diagnostics/src/check.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_phone.dart';

void main() {
  useFakePhone();

  group('list', () {
    testWidgets('runs what needs no hands, then opens the first page; back ends the run', (tester) async {
      await open(tester);
      expect(find.textContaining('Lay the phone on a table'), findsOne);
      expect(find.byTooltip('Share report'), findsNothing);
      await tap(tester, 'Test everything');
      expect(find.text(Check.touch.hint!), findsOne);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('12 untested, 13 passed'), findsOne);
      expectResult(
        tester,
        Check.battery,
        Outcome.passed,
        'Holds about 4200 of 4400 mAh (95 %), charged 120 times, 30 °C',
      );
      expectResult(tester, Check.vibration, Outcome.passed, 'The motion sensor feels it');
      expectResult(tester, Check.speakers, Outcome.passed, 'The microphone hears both');
      expectResult(tester, Check.mobile, Outcome.passed, 'The SIM card answers');
      expectResult(tester, Check.touch, Outcome.untested, '');
      expect(phone.volume, 0.2);
      expect(find.text('Test everything again'), findsOne);

      // Only what is left runs, and a skipped page moves on to the next.
      phone.calls.clear();
      await tap(tester, 'Test what is left (12)');
      await tap(tester, 'The rest does not answer');
      await tap(tester, 'Skip');
      expect(find.text(Check.display.hint!), findsOne);
      expect(phone.named('battery'), isEmpty);
    });

    testWidgets('stop ends the run after the check that runs', (tester) async {
      await open(tester);
      await tester.tap(find.text('Test everything'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Testing: Motion sensor. Let the phone lie still.'), findsOne);
      await tap(tester, 'Stop');
      expect(find.text('22 untested, 3 passed'), findsOne);
      expectResult(tester, Check.gyroscope, Outcome.untested, '');
    });

    testWidgets('a missing part is no failure, a refusing one is', (tester) async {
      phone.broken['vibrate'] = PlatformException(code: 'absent');
      phone.broken['battery'] = PlatformException(code: 'failed', message: 'It is on fire');
      await start(tester, Check.vibration);
      expectResult(tester, Check.vibration, Outcome.absent, absent);
      await tap(tester, Check.battery.title);
      expectResult(tester, Check.battery, Outcome.failed, 'It is on fire');
      expect(find.text('23 untested, 1 failed, 1 not there'), findsOne);
    });

    testWidgets('speakers need the microphone to listen', (tester) async {
      phone.granted.clear();
      await start(tester, Check.speakers);
      expectResult(tester, Check.speakers, Outcome.untested, 'Needs the microphone permission');
      expect(phone.named('play'), isEmpty);
    });

    testWidgets('results are still there after a restart, until they are cleared', (tester) async {
      await start(tester, Check.wifi);
      await tester.pumpWidget(const SizedBox());
      await open(tester);
      expectResult(tester, Check.wifi, Outcome.passed, 'Works');
      Future<void> clear(String answer) async {
        await tester.tap(find.byTooltip('Clear results'));
        await tester.pumpAndSettle();
        await tap(tester, answer);
      }

      await clear('Cancel');
      expectResult(tester, Check.wifi, Outcome.passed, 'Works');
      await clear('Clear');
      expectResult(tester, Check.wifi, Outcome.untested, '');
      expect(find.text('Test everything'), findsOne);
    });

    testWidgets('the report is a text file for other apps', (tester) async {
      await start(tester, Check.wifi);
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
