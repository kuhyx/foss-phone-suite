import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/access.dart';

import '../support/fake_android.dart';
import '../support/pump.dart';

void main() {
  late FakeAndroid android;

  setUp(() => android = FakeAndroid());

  group('a page that needs a permission', () {
    Future<void> show(WidgetTester tester, {VoidCallback? onGranted}) =>
        tester.open(
          android,
          (_) => Scaffold(
            body: PermissionGate(
              android: android,
              permissions: const ['p'],
              icon: Icons.history,
              title: 'Your things',
              reason: 'To list them.',
              onGranted: onGranted,
              child: const Text('content'),
            ),
          ),
        );

    testWidgets('opens at once when it is granted', (tester) async {
      android.granted.add('p');
      var times = 0;
      await show(tester, onGranted: () => times++);
      expect(find.text('content'), findsOneWidget);
      await tester.leaveAndReturn();
      expect(times, 1);
    });

    testWidgets('leads to the settings after a refusal', (tester) async {
      android.grantsRequests = false;
      await show(tester);
      expect(find.text('Open settings'), findsNothing);
      await tester.tapText('Allow');
      expect(find.textContaining('allow it in the app settings'), findsOne);
      await tester.tapText('Open settings');
      expect(android.log.last, 'openAppSettings');
      android.granted.add('p');
      await tester.leaveAndReturn();
      expect(find.text('content'), findsOneWidget);
    });

    testWidgets('locks again when the permission is taken away', (
      tester,
    ) async {
      android.granted.add('p');
      await show(tester);
      android.granted.clear();
      await tester.leaveAndReturn();
      expect(find.text('content'), findsNothing);
      expect(find.text('Your things'), findsOneWidget);
    });
  });

  group('an action that needs a permission', () {
    late List<bool> answers;

    Future<void> run(WidgetTester tester) async {
      answers = [];
      await tester.openAction(
        android,
        (context, _) async => answers.add(
          await ensurePermissions(context, android, ['p'], 'Because.'),
        ),
      );
      await tester.tapText('go');
    }

    testWidgets('asks nothing when it is granted', (tester) async {
      android.granted.add('p');
      await run(tester);
      expect(answers, [true]);
    });

    testWidgets('explains, then asks Android', (tester) async {
      await run(tester);
      expect(find.text('Because.'), findsOneWidget);
      expect(answers, isEmpty);
      await tester.tapText('Continue');
      expect(android.log.last, 'requestPermissions p');
      expect(answers, [true]);
    });

    testWidgets('does not ask Android after "Not now" or a tap outside', (
      tester,
    ) async {
      await run(tester);
      await tester.tapText('Not now');
      await tester.tapText('go');
      await tester.tapOutside();
      expect(answers, [false, false]);
      expect(android.log.join(), isNot(contains('requestPermissions')));
    });
  });
}
