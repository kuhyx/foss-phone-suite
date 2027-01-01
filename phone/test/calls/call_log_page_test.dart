import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/access.dart';
import 'package:suite_phone/calls/call_log_page.dart';
import 'package:suite_phone/calls/call_log_store.dart';
import 'package:suite_phone/calls/dial_pad_page.dart';
import 'package:suite_phone/calls/dialer.dart';
import 'package:suite_phone/calls/history_page.dart';
import 'package:suite_phone/calls/ratings.dart';
import 'package:suite_phone/contacts/contact_page.dart';
import 'package:suite_phone/contacts/directory.dart';

import '../support/fake_android.dart';
import '../support/pump.dart';
import '../support/rating_page.dart';
import '../support/sample.dart';

void main() {
  late FakeAndroid android;

  setUp(() => android = FakeAndroid());

  void allow() => android.granted.addAll([
    readCallLog,
    writeCallLog,
    callPhone,
    readPhoneState,
  ]);

  Future<void> show(WidgetTester tester, {bool settle = true}) => tester.open(
    android,
    (services) => CallLogPage(services: services),
    settle: settle,
  );

  testWidgets('says why it needs the call log, then lists the calls', (
    tester,
  ) async {
    android.sampleCalls();
    await show(tester);
    expect(find.widgetWithText(PermissionGate, 'Calls'), findsOneWidget);
    expect(find.text('600'), findsNothing);
    await tester.tapText('Allow');
    expect(
      android.log,
      contains('requestPermissions $readCallLog,$writeCallLog'),
    );
    expect(find.text('600'), findsOneWidget);
  });

  testWidgets('says that there are no calls yet', (tester) async {
    allow();
    await show(tester);
    expect(find.text('Empty'), findsOneWidget);
    expect(find.byTooltip('Clear'), findsNothing);
  });

  testWidgets('says why the log could not be read, and tries again', (
    tester,
  ) async {
    allow();
    android
      ..sampleCalls()
      ..failing.add('query');
    await show(tester);
    expect(find.text('Unreadable'), findsOneWidget);
    expect(find.textContaining('query failed'), findsOneWidget);
    android.failing.clear();
    await tester.leaveAndReturn();
    expect(find.text('600'), findsOneWidget);
  });

  testWidgets('shows that it is loading', (tester) async {
    allow();
    final answer = Completer<void>();
    android.waitFor['query'] = answer.future;
    await show(tester, settle: false);
    await tester.pump();
    expect(find.byType(AppProgress), findsOneWidget);
    answer.complete();
    await tester.pumpAndSettle();
    expect(find.text('Empty'), findsOneWidget);
  });

  testWidgets('keeps the day heading in line with the rows', (tester) async {
    allow();
    android.sampleCalls();
    await show(tester);
    expect(
      tester.getTopLeft(find.text('Today')).dx,
      tester.getTopLeft(find.byType(CircleAvatar).first).dx,
    );
  });

  testWidgets('groups the calls by day and caller', (tester) async {
    allow();
    android
      ..sampleCalls()
      ..sampleContacts()
      ..granted.add('android.permission.READ_CONTACTS');
    await show(tester);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Yesterday'), findsOneWidget);
    expect(find.text('Anna Nowak (2)'), findsOneWidget);
    expect(find.text('Hidden'), findsOneWidget);
    // The name in the log itself, on a row below the fold.
    expect(find.text('Pizza', skipOffstage: false), findsOneWidget);
    expect(find.byTooltip('Call Hidden'), findsNothing);
    final context = tester.element(find.text('Anna Nowak (2)'));
    final missed = tester.widget<Text>(find.text('Anna Nowak (2)'));
    expect(missed.style?.color, Theme.of(context).colorScheme.error);
    expect(find.textContaining('Missed · '), findsOneWidget);
  });

  testWidgets('calls back', (tester) async {
    allow();
    android.sampleCalls();
    await show(tester);
    await tester.tapTip('Call 600');
    expect(android.log.last, 'placeCall 600');
  });

  testWidgets('clears the missed call notice once seen', (tester) async {
    allow();
    await show(tester);
    expect(android.log, isNot(contains('clearMissedCalls')));
    android.isDialer = true;
    await tester.leaveAndReturn();
    expect(android.log, contains('clearMissedCalls'));
  });

  testWidgets('shows the calls even when the notice stays', (tester) async {
    allow();
    android
      ..sampleCalls()
      ..isDialer = true
      ..failing.add('clearMissedCalls');
    await show(tester);
    expect(find.text('600'), findsOneWidget);
  });

  testWidgets('shows a new call without being asked', (tester) async {
    allow();
    await show(tester);
    android
      ..sampleCalls()
      ..changeController.add(null);
    await tester.pumpAndSettle();
    expect(find.text('600'), findsOneWidget);
  });

  testWidgets('is deleted as a whole only after a question', (tester) async {
    allow();
    android.sampleCalls();
    await show(tester);
    await tester.tapTip('Clear');
    await tester.tapText('Cancel');
    expect(android.ops, isEmpty);
    await tester.tapTip('Clear');
    android.tables[callsUri] = [];
    await tester.tapText('Delete');
    expect(android.ops.single.uri, callsUri);
    expect(find.text('Empty'), findsOneWidget);
  });

  testWidgets('says so when it cannot be deleted', (tester) async {
    allow();
    android
      ..sampleCalls()
      ..failing.add('batch');
    await show(tester);
    await tester.tapTip('Clear');
    await tester.tapText('Delete');
    expect(find.textContaining('✕ Delete: '), findsOneWidget);
    expect(find.text('600'), findsOneWidget);
  });

  testWidgets('opens the dial pad and the history of a row', (tester) async {
    allow();
    android.sampleCalls();
    await show(tester);
    await tester.tapTip('Dialpad');
    expect(find.byType(DialPadPage), findsOneWidget);
    await tester.systemBack();
    await tester.tapText('600');
    expect(find.byType(HistoryPage), findsOneWidget);
    android.tables[callsUri] = [];
    await tester.systemBack();
    expect(find.text('Empty'), findsOneWidget);
  });

  group('search', () {
    Future<void> search(WidgetTester tester, String text) async {
      allow();
      android
        ..granted.add('android.permission.READ_CONTACTS')
        ..sampleCalls()
        ..sampleContacts();
      await tester.open(android, (services) {
        unawaited(services.directory.reload());
        return CallLogPage(services: services);
      });
      await tester.enterText(find.byType(TextField), text);
      await tester.pumpAndSettle();
    }

    testWidgets('finds calls and contacts by number, and can call it', (
      tester,
    ) async {
      await search(tester, '600 100');
      expect(find.text('Contact'), findsOneWidget);
      expect(find.text('600'), findsNothing);
      await tester.tapText('Call 600 100');
      expect(android.log.join(), contains('placeCall 600 100'));
    });

    testWidgets('opens a contact found by name', (tester) async {
      await search(tester, 'anna');
      expect(find.textContaining('Call anna'), findsNothing);
      await tester.tapText('Contact');
      expect(find.byType(ContactPage), findsOneWidget);
    });

    testWidgets('shows the closest when nothing fits', (tester) async {
      await search(tester, 'annna');
      expect(find.text('Contact'), findsWidgets);
    });
  });

  testWidgets('lists spam on its own once you report it', (tester) async {
    allow();
    android.sampleCalls();
    await show(tester);
    await tester.tapText('Spam');
    expect(find.text('Clean'), findsOneWidget);
    await tester.tapText('All');
    await tester.tapText('600');
    await tester.tapText('Spam');
    expect(find.text('Reported'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Spam'), findsNothing);
    await tester.systemBack();
    expect(find.textContaining('Spam · Outgoing'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Spam'));
    await tester.pumpAndSettle();
    expect(find.text('600'), findsOneWidget);
    expect(find.text('Hidden'), findsNothing);
    await tester.tapText('600');
    await tester.tapText('Trust');
    expect(find.text('Reported'), findsNothing);
    expect(find.widgetWithText(ListTile, 'Spam'), findsOneWidget);
    await tester.systemBack();
    expect(find.text('Clean'), findsOneWidget);
  });

  group('strangers', () {
    const card = 'Spam?';
    const ratedBadly = 'Spam? · Missed';

    setUp(() {
      allow();
      android
        ..granted.add(readContacts)
        ..pages['${ratingSite}158000100'] = ratingPage(bad: 10)
        ..tables[callsUri] = [
          {
            '_id': 1,
            'number': '+48158000100',
            'type': 3,
            'date': DateTime.now().millisecondsSinceEpoch,
          },
        ];
    });

    Iterable<String> fetched() =>
        android.log.where((line) => line.startsWith('fetch'));

    Future<void> showWithContacts(WidgetTester tester) =>
        tester.open(android, (services) {
          unawaited(services.directory.reload());
          return CallLogPage(services: services);
        });

    testWidgets('are looked up only after a yes', (tester) async {
      await showWithContacts(tester);
      expect(find.text(card), findsOneWidget);
      expect(fetched(), isEmpty);
      await tester.tapText('Enable');
      expect(find.text(card), findsNothing);
      expect(fetched(), hasLength(1));
      expect(find.textContaining(ratedBadly), findsOneWidget);
      await tester.leaveAndReturn();
      expect(fetched(), hasLength(1));
    });

    testWidgets('stay unknown after a no, until the switch', (tester) async {
      await showWithContacts(tester);
      await tester.tapText('No');
      expect(find.text(card), findsNothing);
      expect(fetched(), isEmpty);
      await tester.tapText('Spam');
      expect(find.text('Clean'), findsOneWidget);
      await tester.tapText('Lookup');
      expect(find.text('Clean'), findsNothing);
      expect(find.textContaining(ratedBadly), findsOneWidget);
      await tester.tapText('Lookup');
      expect(find.text('Clean'), findsOneWidget);
    });

    testWidgets('need the contacts, to leave those out', (tester) async {
      android
        ..granted.remove(readContacts)
        ..grantsRequests = false;
      await showWithContacts(tester);
      await tester.tapText('Enable');
      expect(find.textContaining('Contacts'), findsOneWidget);
      expect(find.text(card), findsOneWidget);
      android.grantsRequests = true;
      await tester.tapText('Enable');
      expect(find.textContaining(ratedBadly), findsOneWidget);
    });

    testWidgets('are forgotten with the log', (tester) async {
      await showWithContacts(tester);
      await tester.tapText('Enable');
      expect(android.lists['ratings'], hasLength(1));
      android.tables[callsUri] = [];
      await tester.leaveAndReturn();
      expect(android.lists['ratings'], isEmpty);
    });

    testWidgets('stay as they are when nothing can be saved', (tester) async {
      android.lists['lookup'] = ['on'];
      // Of a number that is no longer in the log, so it has to go.
      android.lists['ratings'] = ['158000199|2026-01-01|0|5|5||'];
      android.failing.add('setList');
      await showWithContacts(tester);
      expect(find.textContaining('Missed'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
