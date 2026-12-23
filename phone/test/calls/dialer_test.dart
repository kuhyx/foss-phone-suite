import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:suite_phone/app/android.dart';
import 'package:suite_phone/calls/dialer.dart';

import '../support/fake_android.dart';
import '../support/pump.dart';

const _twoSims = [Sim('a', 'Home'), Sim('b', 'Work')];

/// Android takes its time to say whether it places the call.
class _SlowAndroid extends FakeAndroid {
  final placing = Completer<void>();

  @override
  Future<void> placeCall(String number, {String? simId}) async {
    await placing.future;
    await super.placeCall(number, simId: simId);
  }
}

void main() {
  late FakeAndroid android;

  setUp(() => android = FakeAndroid());

  /// What left the app, without the questions asked on the way.
  List<String> done() => [
    for (final entry in android.log)
      if (!entry.startsWith(
        RegExp('isEmergency|hasPermissions|isDefaultDialer|sims'),
      ))
        entry,
  ];

  void allowCalls() => android.granted.addAll([callPhone, readPhoneState]);

  Future<void> call(WidgetTester tester, String number) async {
    await tester.openAction(
      android,
      (context, _) => dial(context, android, number),
    );
    await tester.tapText('go');
  }

  group('emergency', () {
    testWidgets('goes out at once from the default phone app', (tester) async {
      android
        ..isDialer = true
        ..simList = _twoSims;
      allowCalls();
      await call(tester, '112');
      expect(done(), ['placeCall 112']);
    });

    testWidgets('never waits for a permission or a question', (tester) async {
      android.simList = _twoSims;
      await call(tester, '112');
      expect(done(), ['systemDial 112']);
      expect(find.text('Continue'), findsNothing);
    });

    testWidgets('goes to the system app without the permission', (
      tester,
    ) async {
      android.isDialer = true;
      await call(tester, '112');
      expect(done(), ['systemDial 112']);
    });

    testWidgets('tries the system app when the call is refused', (
      tester,
    ) async {
      android
        ..isDialer = true
        ..failing.add('placeCall');
      allowCalls();
      await call(tester, '112');
      expect(done(), ['placeCall 112', 'systemDial 112']);
    });

    testWidgets('places the call itself without a system app', (tester) async {
      android.failing.add('systemDial');
      await call(tester, '112');
      expect(done(), ['systemDial 112', 'placeCall 112']);
    });

    testWidgets('says so when nothing can place the call', (tester) async {
      android.failing.addAll(['systemDial', 'placeCall']);
      await call(tester, '112');
      expect(find.textContaining('could not call 112'), findsOneWidget);
    });

    testWidgets('is known even when Android cannot tell', (tester) async {
      android.failing.add('isEmergency');
      for (final number in ['112', '911', '999', ' 112 ']) {
        android.log.clear();
        await call(tester, number);
        expect(done(), ['systemDial $number']);
      }
    });
  });

  group('a normal call', () {
    testWidgets('goes out exactly as typed', (tester) async {
      allowCalls();
      await call(tester, '+48 (600) 100-200,,1#');
      expect(done(), ['placeCall +48 (600) 100-200,,1#']);
    });

    testWidgets('without a number does nothing', (tester) async {
      await call(tester, '  ');
      expect(android.log, isEmpty);
    });

    testWidgets('asks for the permission first, with the reason', (
      tester,
    ) async {
      await call(tester, '600');
      expect(find.textContaining('needs your permission'), findsOneWidget);
      expect(done(), isEmpty);
      await tester.tapText('Continue');
      expect(done(), [
        'requestPermissions $callPhone,$readPhoneState',
        'placeCall 600',
      ]);
    });

    testWidgets('is handed to the system app after "Not now"', (tester) async {
      await call(tester, '600');
      await tester.tapText('Not now');
      expect(done(), ['systemDial 600']);
    });

    testWidgets('still goes out when only the SIM list is refused', (
      tester,
    ) async {
      android
        ..granted.add(callPhone)
        ..grantsRequests = false
        ..failing.add('sims');
      await call(tester, '600');
      await tester.tapText('Continue');
      expect(done().last, 'placeCall 600');
    });

    testWidgets('is handed to the system app when Android refuses it', (
      tester,
    ) async {
      allowCalls();
      android.failing.add('placeCall');
      await call(tester, '600');
      expect(done(), ['placeCall 600', 'systemDial 600']);
    });

    testWidgets('is handed over even after its page closed', (tester) async {
      final slow = _SlowAndroid()..failing.add('placeCall');
      android = slow;
      allowCalls();
      await call(tester, '600');
      await tester.pumpWidget(const SizedBox());
      slow.placing.complete();
      await tester.pumpAndSettle();
      expect(done(), ['placeCall 600', 'systemDial 600']);
    });

    testWidgets('says so when nothing can place it', (tester) async {
      allowCalls();
      android.failing.addAll(['systemDial', 'placeCall']);
      await call(tester, '600');
      expect(find.textContaining('Could not place the call'), findsOneWidget);
    });

    testWidgets('says so when it was refused and no app takes it', (
      tester,
    ) async {
      android.failing.add('systemDial');
      await call(tester, '600');
      await tester.tapText('Not now');
      expect(find.textContaining('Could not place the call'), findsOneWidget);
    });
  });

  group('two SIMs', () {
    setUp(() {
      allowCalls();
      android.simList = _twoSims;
    });

    testWidgets('ask which one to use', (tester) async {
      await call(tester, '600');
      expect(done(), isEmpty);
      await tester.tapText('Work');
      expect(done(), ['placeCall 600 on b']);
    });

    testWidgets('no call when the question is dismissed', (tester) async {
      await call(tester, '600');
      await tester.tapOutside();
      expect(find.text('Work'), findsNothing);
      expect(done(), isEmpty);
    });

    testWidgets('no question when one is the default', (tester) async {
      android.simList = const [Sim('a', 'Home', isDefault: true), Sim('b', '')];
      await call(tester, '600');
      expect(done(), ['placeCall 600']);
    });
  });

  group('codes', () {
    testWidgets('*#06# points to About phone', (tester) async {
      await call(tester, '*#06#');
      expect(find.textContaining('IMEI'), findsWidgets);
      await tester.tapText('About phone');
      expect(done(), ['openDeviceInfo']);
    });

    testWidgets('*#06# can be closed', (tester) async {
      await call(tester, '*#06#');
      await tester.tapText('Close');
      expect(done(), isEmpty);
    });

    testWidgets('secret codes are sent to Android', (tester) async {
      await call(tester, '*#*#4636#*#*');
      expect(done(), ['sendSpecialCode 4636']);
    });

    testWidgets('a refused secret code says what is needed', (tester) async {
      android.failing.add('sendSpecialCode');
      await call(tester, '*#*#4636#*#*');
      expect(
        find.textContaining('must be your default phone app'),
        findsOneWidget,
      );
    });

    testWidgets('network codes are placed as calls', (tester) async {
      allowCalls();
      await call(tester, '*100#');
      expect(done(), ['placeCall *100#']);
    });
  });

  group('voicemail', () {
    Future<void> hold(WidgetTester tester) async {
      await tester.openAction(
        android,
        (context, _) => dialVoicemail(context, android),
      );
      await tester.tapText('go');
    }

    testWidgets('is called', (tester) async {
      allowCalls();
      await hold(tester);
      expect(done(), ['callVoicemail']);
    });

    testWidgets('is not called without the permission', (tester) async {
      await hold(tester);
      await tester.tapText('Not now');
      expect(done(), isEmpty);
    });

    testWidgets('says why when there is none', (tester) async {
      allowCalls();
      android.failing.add('callVoicemail');
      await hold(tester);
      expect(find.textContaining('Could not call voicemail'), findsOneWidget);
    });
  });
}
