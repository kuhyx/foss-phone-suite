import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/calls/call_log_page.dart';
import 'package:suite_phone/calls/call_log_store.dart';
import 'package:suite_phone/calls/dialer.dart';

import '../support/fake_android.dart';
import '../support/pump.dart';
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
    expect(find.textContaining('needs access to the call log'), findsOneWidget);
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
    expect(find.text('No calls yet'), findsOneWidget);
    expect(find.byTooltip('Delete all'), findsNothing);
  });

  testWidgets('says why the log could not be read, and tries again', (
    tester,
  ) async {
    allow();
    android
      ..sampleCalls()
      ..failing.add('query');
    await show(tester);
    expect(find.text('The call log could not be read'), findsOneWidget);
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
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    answer.complete();
    await tester.pumpAndSettle();
    expect(find.text('No calls yet'), findsOneWidget);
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
    expect(find.text('Hidden number'), findsOneWidget);
    expect(find.text('Pizza'), findsOneWidget); // The name in the log itself.
    expect(find.byTooltip('Call Hidden number'), findsNothing);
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
    await tester.tapTip('Delete all');
    await tester.tapText('Cancel');
    expect(android.ops, isEmpty);
    await tester.tapTip('Delete all');
    android.tables[callsUri] = [];
    await tester.tapText('Delete');
    expect(android.ops.single.uri, callsUri);
    expect(find.text('No calls yet'), findsOneWidget);
  });

  testWidgets('says so when it cannot be deleted', (tester) async {
    allow();
    android
      ..sampleCalls()
      ..failing.add('batch');
    await show(tester);
    await tester.tapTip('Delete all');
    await tester.tapText('Delete');
    expect(find.textContaining('Could not delete the log'), findsOneWidget);
    expect(find.text('600'), findsOneWidget);
  });

  testWidgets('opens the dial pad and the history of a row', (tester) async {
    allow();
    android.sampleCalls();
    await show(tester);
    await tester.tapTip('Dial pad');
    expect(find.text('Dial'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tapText('600');
    expect(find.text('Call history'), findsOneWidget);
    android.tables[callsUri] = [];
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('No calls yet'), findsOneWidget);
  });
}
