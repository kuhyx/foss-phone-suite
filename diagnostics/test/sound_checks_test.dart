import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuhy_diagnostics/src/check.dart';
import 'package:kuhy_diagnostics/src/sound.dart';
import 'package:suite_kit/suite_kit.dart';

import 'fake_phone.dart';

void main() {
  useFakePhone();

  group('counting', () {
    testWidgets('beeps in the earpiece', (tester) async {
      await start(tester, Check.earpiece);
      await tap(tester, 'Start');
      await tester.pump(const Duration(seconds: 1));
      final arguments = phone.named('play').single.arguments as Map;
      expect(arguments['earpiece'], isTrue);
      // A beep and a pause of 12000 frames each, 4 bytes a frame.
      final beeps = (arguments['sound'] as Uint8List).length ~/ (2 * 12000 * 4);
      expect(beeps, inInclusiveRange(2, 4));
      await tap(tester, '$beeps');
      await expectResult(tester, Check.earpiece, Outcome.passed, 'Counted all $beeps');
    });

    testWidgets('flashes; the wrong count fails', (tester) async {
      await start(tester, Check.flash);
      await tap(tester, 'Start');
      // Nothing moves on the page while the light flashes.
      await tester.pump(const Duration(seconds: 5));
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      final flashes = phone.named('torch').where((call) => (call.arguments as Map)['on'] as bool).length;
      expect(phone.named('torch'), hasLength(2 * flashes));
      await tap(tester, '0');
      await expectResult(tester, Check.flash, Outcome.failed, 'Counted 0 of $flashes');
    });

    testWidgets('a phone without a flash', (tester) async {
      phone.broken['torch'] = PlatformException(code: 'absent');
      await start(tester, Check.flash);
      await tap(tester, 'Start');
      await expectResult(tester, Check.flash, Outcome.absent, absent);
    });
  });

  group('microphones', () {
    final talk = tones([(300, 300)], const Duration(seconds: 1));

    Future<void> record(WidgetTester tester) async {
      await tester.tap(find.text('Start'));
      await tester.pump();
      expect(find.text('Speak now'), findsOne);
      await tester.pump(const Duration(seconds: 3));
    }

    testWidgets('play back what was said', (tester) async {
      phone.recording = talk;
      await start(tester, Check.microphone);
      await record(tester);
      expect(find.text('Listen'), findsOne);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      await tap(tester, 'Yes');
      await expectResult(tester, Check.microphone, Outcome.passed, '');
      expect((phone.named('play').single.arguments as Map)['sound'], Uint8List.sublistView(talk));
    });

    testWidgets('silence tells which ones are dead', (tester) async {
      phone.recording = Int16List(1000);
      await start(tester, Check.microphone);
      await record(tester);
      await tester.pumpAndSettle();
      await expectResult(tester, Check.microphone, Outcome.failed, 'Both microphones record only silence');
      phone.recording = tones([(300, 0)], const Duration(seconds: 1));
      await again(tester, Check.microphone);
      await record(tester);
      await tester.pumpAndSettle();
      await expectResult(
        tester,
        Check.microphone,
        Outcome.failed,
        'One of the two microphones records only silence',
      );
    });

    testWidgets('no permission, no microphone, or a user who left', (tester) async {
      phone.granted.clear();
      await start(tester, Check.microphone);
      await tap(tester, 'Start');
      await expectResult(tester, Check.microphone, Outcome.untested, 'Needs the microphone permission');

      phone.granted.add(SuitePermission.microphone);
      await tap(tester, Check.microphone.title);
      await record(tester);
      await tap(tester, 'Skip');
      await expectResult(tester, Check.microphone, Outcome.untested, '');

      phone.broken['record'] = PlatformException(code: 'failed', message: 'The microphone stopped: -3');
      await tap(tester, Check.microphone.title);
      await tap(tester, 'Start');
      await expectResult(tester, Check.microphone, Outcome.failed, 'The microphone stopped: -3');
    });

    testWidgets('leaving while it records throws the recording away', (tester) async {
      await start(tester, Check.microphone);
      await tester.tap(find.text('Start'));
      await tester.pump();
      await tap(tester, 'Skip');
      await tester.pump(const Duration(seconds: 3));
      expect(phone.named('play'), isEmpty);
      await expectResult(tester, Check.microphone, Outcome.untested, '');
    });
  });
}
