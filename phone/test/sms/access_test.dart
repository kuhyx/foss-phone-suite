import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/sms/access_notes.dart';
import 'package:suite_phone/sms/sms_access.dart';

import '../support/pump.dart';
import 'support/bench.dart';

const _notifications = 'android.permission.POST_NOTIFICATIONS';
const _ownNumber = 'android.permission.READ_PHONE_NUMBERS';
const _announce = 'requestPermissions $_notifications,$_ownNumber';

void main() {
  Bench withAnna({required bool canRead}) {
    final bench = Bench(isDefault: false, canRead: canRead);
    bench.messages.addThread(7, [anna], snippet: 'See you at six');
    return bench;
  }

  group('without access', () {
    late Bench bench;
    setUp(() => bench = withAnna(canRead: false));

    testWidgets('the role shows the messages', (tester) async {
      await tester.openInbox(bench);
      expect(find.text('See you at six'), findsNothing);
      // The role brings the permission to read with it.
      bench.android.granted.add(readSms);
      await tester.tapText('Set as default');
      expect(find.text('See you at six'), findsOneWidget);
      expect(find.byType(RoleNote), findsNothing);
      expect(bench.android.log, contains(_announce));
    });

    testWidgets('they can be read without the role', (tester) async {
      await tester.openInbox(bench);
      await tester.tapText('Only read');
      expect(bench.android.log, contains('requestPermissions $readSms'));
      expect(bench.sms.log, isNot(contains('requestDefault')));
      expect(find.text('See you at six'), findsOneWidget);
      expect(find.byType(RoleNote), findsOneWidget);
    });

    testWidgets('a refused role leads to the settings', (tester) async {
      bench.sms.acceptsRole = false;
      await tester.openInbox(bench);
      expect(find.text('Open settings'), findsNothing);
      await tester.tapText('Set as default');
      expect(bench.android.log, isNot(contains(_announce)));
      await tester.tapText('Open settings');
      expect(bench.android.log, contains('openAppSettings'));
    });

    testWidgets('refused reading leads to the settings', (tester) async {
      bench.android.grantsRequests = false;
      await tester.openInbox(bench);
      await tester.tapText('Only read');
      expect(find.text('See you at six'), findsNothing);
      await tester.tapText('Open settings');
      expect(bench.android.log, contains('openAppSettings'));
    });

    testWidgets('they show up after a visit to the settings', (tester) async {
      await tester.openInbox(bench);
      bench.sms.isRole = true;
      bench.android.granted.add(readSms);
      await tester.leaveAndReturn();
      expect(find.text('See you at six'), findsOneWidget);
      expect(find.byType(RoleNote), findsNothing);
    });

    for (final look in Look.values) {
      testWidgets('both ways fit in ${look.name}', (tester) async {
        bench.sms.acceptsRole = false;
        await tester.openInbox(bench, look: look);
        await tester.tapText('Set as default');
        for (final way in ['Only read', 'Set as default', 'Open settings']) {
          await tester.ensureVisible(find.text(way));
          expect(find.text(way).hitTestable(), findsOneWidget);
        }
      });
    }
  });

  group('while the messages can only be read', () {
    late Bench bench;
    setUp(() => bench = withAnna(canRead: true));

    testWidgets('the note goes away with the role', (tester) async {
      await tester.openInbox(bench);
      await tester.tapText('Set as default');
      expect(find.byType(RoleNote), findsNothing);
      expect(find.text('See you at six'), findsOneWidget);
    });

    testWidgets('a refused role leads to the settings', (tester) async {
      bench.sms.acceptsRole = false;
      await tester.openInbox(bench);
      expect(find.text('Open settings'), findsNothing);
      await tester.tapText('Set as default');
      await tester.tapText('Open settings');
      expect(bench.android.log, contains('openAppSettings'));
    });

    testWidgets('the other app may be opened instead', (tester) async {
      var opened = 0;
      await tester.openSms(
        bench,
        (sms) => Scaffold(
          body: RoleNote(sms: sms, onOther: () => opened++),
        ),
      );
      await tester.tapText('Open in other app');
      expect(opened, 1);
    });

    for (final look in Look.values) {
      testWidgets('the note fits in ${look.name}', (tester) async {
        bench.sms.acceptsRole = false;
        final sms = await tester.openSms(
          bench,
          (sms) => Scaffold(
            body: ListenableBuilder(
              listenable: sms.access,
              builder: (_, _) => SingleChildScrollView(
                child: RoleNote(sms: sms, onOther: () {}),
              ),
            ),
          ),
          look: look,
        );
        await sms.becomeDefault();
        await tester.pumpAndSettle();
        for (final way in [
          'Open in other app',
          'Open settings',
          'Set as default',
        ]) {
          await tester.ensureVisible(find.text(way));
          expect(find.text(way).hitTestable(), findsOneWidget);
        }
      });
    }
  });
}
