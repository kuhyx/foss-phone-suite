import 'package:flutter_test/flutter_test.dart';
import 'package:suite_phone/app/services.dart';
import 'package:suite_phone/calls/call_log_store.dart';
import 'package:suite_phone/calls/dialer.dart';
import 'package:suite_phone/calls/history_page.dart';
import 'package:suite_phone/contacts/contact_page.dart';
import 'package:suite_phone/contacts/edit_page.dart';

import '../support/fake_android.dart';
import '../support/pump.dart';
import '../support/sample.dart';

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
    expect(find.textContaining('Could not write a message'), findsOneWidget);
  });

  testWidgets('a hidden number offers nothing to call', (tester) async {
    await show(tester, [call(1, number: '')]);
    expect(find.text('Hidden number'), findsOneWidget);
    expect(find.text('Call'), findsNothing);
    expect(find.text('Block'), findsNothing);
  });

  testWidgets('an unknown number becomes a contact', (tester) async {
    final services = await show(tester, [call(1)]);
    await tester.tapText('Add contact');
    expect(find.byType(EditPage), findsOneWidget);
    android
      ..sampleContacts()
      ..granted.add('android.permission.READ_CONTACTS');
    await services.directory.reload();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tapText('Discard');
    expect(find.text('Anna Nowak'), findsOneWidget);
    expect(find.text('Add contact'), findsNothing);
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
    await tester.tapOn(find.byTooltip('Delete this call').first);
    expect(find.text('Delete this call?'), findsOneWidget);
    await tester.tapText('Cancel');
    expect(android.ops, isEmpty);
    await tester.tapOn(find.byTooltip('Delete this call').first);
    await tester.tapText('Delete');
    expect(find.text('Incoming, 1:05'), findsNothing);
    expect(find.text('Missed'), findsOneWidget);
    await tester.tapTip('Delete this call');
    await tester.tapText('Delete');
    expect(android.ops.map((op) => op.uri), ['$callsUri/2', '$callsUri/1']);
    expect(find.text('Call history'), findsNothing);
  });

  testWidgets('deletes all of them', (tester) async {
    await show(tester, [call(2), call(1)]);
    await tester.tapTip('Delete all of these');
    expect(find.text('Delete 2 calls?'), findsOneWidget);
    await tester.tapText('Delete');
    expect(android.ops, hasLength(2));
    expect(find.text('Call history'), findsNothing);
  });

  testWidgets('keeps the calls when they cannot be deleted', (tester) async {
    android.failing.add('batch');
    await show(tester, [call(1)]);
    await tester.tapTip('Delete this call');
    await tester.tapText('Delete');
    expect(
      find.textContaining('Could not delete from the log'),
      findsOneWidget,
    );
    expect(find.text('Missed'), findsOneWidget);
  });
}
