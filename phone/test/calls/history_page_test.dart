import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/services.dart';
import 'package:suite_phone/calls/call_log_store.dart';
import 'package:suite_phone/calls/dialer.dart';
import 'package:suite_phone/calls/history_page.dart';
import 'package:suite_phone/contacts/contact_page.dart';
import 'package:suite_phone/contacts/edit_page.dart';

import '../support/fake_android.dart';
import '../support/pump.dart';
import '../support/sample.dart';

// The count marks the delete of all of them; the rows have their own.
final Finder _deleteAll = find.widgetWithIcon(IconButton, Icons.delete_sweep);

void main() {
  late FakeAndroid android;

  setUp(
    () => android = FakeAndroid()..granted.addAll([callPhone, readPhoneState]),
  );

  LoggedCall call(int id, {String number = '600 100 200', int seconds = 0}) =>
      LoggedCall(
        id: id,
        number: number,
        kind: seconds > 0 ? CallKind.incoming : CallKind.missed,
        at: DateTime(2026, 12, 21, 9, id),
        length: Duration(seconds: seconds),
      );

  /// Opened the way the call log does, so that the page can close itself.
  Future<Services> show(WidgetTester tester, List<LoggedCall> calls) async {
    late Services opened;
    await tester.openAction(android, (context, services) async {
      opened = services;
      await pushPage(
        context,
        HistoryPage(services: services, group: CallGroup(calls)),
      );
    });
    await tester.tapText('go');
    return opened;
  }

  testWidgets('lists each call with its length', (tester) async {
    await show(tester, [call(2, seconds: 65), call(1)]);
    expect(find.text('Incoming, 1:05'), findsOneWidget);
    expect(find.text('Missed'), findsOneWidget);
  });

  testWidgets('calls and writes', (tester) async {
    await show(tester, [call(1)]);
    await tester.tapText('Call');
    expect(android.log.last, 'placeCall 600 100 200');
    await tester.tapText('Message');
    expect(android.log.last, 'openUri sms:600%20100%20200');
  });

  testWidgets('says so when no app can write a message', (tester) async {
    android.failing.add('openUri');
    await show(tester, [call(1)]);
    await tester.tapText('Message');
    expect(find.textContaining('✕ Message: '), findsOneWidget);
  });

  testWidgets('a hidden number offers nothing to call', (tester) async {
    await show(tester, [call(1, number: '')]);
    expect(find.text('Hidden'), findsOneWidget);
    expect(find.text('Call'), findsNothing);
    expect(find.text('Block'), findsNothing);
  });

  testWidgets('an unknown number becomes a contact', (tester) async {
    final services = await show(tester, [call(1)]);
    await tester.tapText('Add');
    expect(find.byType(EditPage), findsOneWidget);
    android
      ..sampleContacts()
      ..granted.add('android.permission.READ_CONTACTS');
    await services.directory.reload();
    await tester.systemBack();
    await tester.tapText('Discard');
    expect(find.text('Anna Nowak'), findsOneWidget);
    expect(find.text('Add'), findsNothing);
    await tester.tapText('Contact');
    expect(find.byType(ContactPage), findsOneWidget);
  });

  testWidgets('blocks the number', (tester) async {
    android.isDialer = true;
    await show(tester, [call(1)]);
    await tester.tapText('Block');
    expect(find.text('Block 600 100 200?'), findsOneWidget);
  });

  testWidgets('deletes one call, and closes after the last', (tester) async {
    await show(tester, [call(2, seconds: 65), call(1)]);
    await tester.tapOn(find.byTooltip('Delete').first);
    expect(find.text('Delete?'), findsOneWidget);
    expect(find.textContaining('× 1'), findsOneWidget);
    await tester.tapText('Cancel');
    expect(android.ops, isEmpty);
    await tester.tapOn(find.byTooltip('Delete').first);
    await tester.tapText('Delete');
    expect(find.text('Incoming, 1:05'), findsNothing);
    expect(find.text('Missed'), findsOneWidget);
    await tester.tapOn(_deleteAll);
    await tester.tapText('Delete');
    expect(android.ops.map((op) => op.uri), ['$callsUri/2', '$callsUri/1']);
    expect(find.text('History'), findsNothing);
  });

  testWidgets('deletes all of them', (tester) async {
    await show(tester, [call(2), call(1)]);
    expect(
      find.descendant(of: _deleteAll, matching: find.text('2')),
      findsOneWidget,
    );
    await tester.tapOn(_deleteAll);
    expect(find.text('Delete?'), findsOneWidget);
    expect(find.textContaining('× 2'), findsOneWidget);
    await tester.tapText('Delete');
    expect(android.ops, hasLength(2));
    expect(find.text('History'), findsNothing);
  });

  testWidgets('keeps the calls when they cannot be deleted', (tester) async {
    android.failing.add('batch');
    await show(tester, [call(1)]);
    await tester.tapOn(_deleteAll);
    await tester.tapText('Delete');
    expect(find.textContaining('✕ Delete: '), findsOneWidget);
    expect(find.text('Missed'), findsOneWidget);
  });
}
