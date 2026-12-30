import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/sms/new_message_page.dart';
import 'package:suite_phone/sms/sms_android.dart';

import '../support/pump.dart';
import 'conversation_support.dart';
import 'support/bench.dart';

/// The rows of the dialog, such as "Type: Text message (SMS)".
Finder row(String text) => find.text(text, findRichText: true);

void main() {
  testWidgets('the text is copied, shared and forwarded', (tester) async {
    final copied = tester.watchClipboard();
    final bench = Bench();
    bench.messages.addSms(thread, 'Hello', date: today());
    await tester.openConversation(bench);
    await tester.choose('Hello', 'Copy');
    expect(copied, ['Hello']);
    await tester.choose('Hello', 'Share');
    expect(bench.sms.log, contains('share Hello'));
    await tester.choose('Hello', 'Forward');
    final page = tester.widget<NewMessagePage>(find.byType(NewMessagePage));
    expect(page.text, 'Hello');
    expect(page.files, isEmpty);
  });

  testWidgets('files are shared and forwarded with the text', (tester) async {
    final bench = Bench();
    bench.messages.addMms(thread, [
      ('text/plain', 'Look'),
      ('application/pdf', 'plan.pdf'),
    ], date: today());
    await tester.openConversation(bench);
    await tester.choose('Look', 'Share: plan.pdf');
    final uri = 'content://mms/part/${bench.messages.parts.last['_id']}';
    expect(bench.sms.log, contains('share $uri application/pdf plan.pdf'));
    await tester.choose('Look', 'Forward');
    final page = tester.widget<NewMessagePage>(find.byType(NewMessagePage));
    expect(page.files.single.uri, uri);
    expect(page.files.single.info.name, 'plan.pdf');
  });

  testWidgets('a message is deleted after a question', (tester) async {
    final bench = Bench();
    final id = bench.messages.addSms(thread, 'Hello', date: today());
    await tester.openConversation(bench);
    await tester.choose('Hello', 'Delete');
    // Opening the conversation marked it as read.
    bench.android.batches.clear();
    await tester.tapText('Cancel');
    expect(bench.android.batches, isEmpty);
    expect(find.text('Hello'), findsOneWidget);
    await tester.choose('Hello', 'Delete');
    bench.messages.sms.clear();
    await tester.tapText('Delete');
    final deleted = bench.android.batches.single.$2.single;
    expect(deleted.uri, 'content://sms/$id');
    expect(find.text('Hello'), findsNothing);
  });

  for (final (chat, numbers, name) in const [
    ('the person of the chat', ['+48500600700'], '+48500600700'),
    ('its sender in a group', [anna, '+48700800900'], '+48700800900'),
  ]) {
    testWidgets('the question on a message without text names $chat', (
      tester,
    ) async {
      final bench = Bench();
      bench.messages.addMms(
        thread,
        [],
        messageType: 130,
        date: today(),
        sender: '+48700800900',
      );
      await tester.openConversation(bench, numbers: numbers);
      await tester.choose('Undownloaded', 'Delete');
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(name),
        ),
        findsOneWidget,
      );
    });
  }

  testWidgets('says when a message cannot be deleted', (tester) async {
    final bench = Bench();
    bench.messages.addSms(thread, 'Hello', date: today());
    await tester.openConversation(bench);
    bench.android.failing.add('batch');
    await tester.choose('Hello', 'Delete');
    await tester.tapText('Delete');
    expect(find.textContaining('✕ Delete: '), findsOneWidget);
    expect(find.text('Hello'), findsOneWidget);
  });

  testWidgets('only the default app offers to delete', (tester) async {
    final bench = Bench(isDefault: false);
    bench.messages.addSms(thread, 'Hello', date: today());
    await tester.openConversation(bench);
    await tester.longPress(find.text('Hello'));
    await tester.pumpAndSettle();
    expect(find.text('Copy'), findsOneWidget);
    expect(find.text('Delete'), findsNothing);
  });

  group('details', () {
    testWidgets('of a received text', (tester) async {
      final bench = Bench();
      bench.sms.simList = const [SmsSim(1, 'Orange'), SmsSim(2, 'Play')];
      bench.messages.addSms(
        thread,
        'Hello',
        date: today(5),
        sentDate: today(),
        sim: 2,
      );
      await tester.openConversation(bench);
      await tester.choose('Hello', 'Details');
      expect(row('Type: SMS'), findsOneWidget);
      expect(row('From: Anna Nowak ($anna)'), findsOneWidget);
      expect(row('Sent: Today, 8:00 AM'), findsOneWidget);
      expect(row('Received: Today, 8:05 AM'), findsOneWidget);
      expect(row('SIM: Play'), findsOneWidget);
      await tester.tapText('Close');
      expect(row('SIM: Play'), findsNothing);
    });

    testWidgets('of a multimedia message', (tester) async {
      final bench = Bench();
      bench.messages.addMms(
        thread,
        [('text/plain', 'Hello')],
        box: 2,
        subject: 'Trip',
        size: 2048,
        date: today(),
      );
      await tester.openConversation(bench);
      expect(find.text('Trip'), findsOneWidget);
      await tester.choose('Hello', 'Details');
      expect(row('Type: MMS'), findsOneWidget);
      expect(row('Subject: Trip'), findsOneWidget);
      expect(row('To: Anna Nowak ($anna)'), findsOneWidget);
      expect(row('State: Sent'), findsOneWidget);
      expect(row('Size: 2 KB'), findsOneWidget);
      expect(find.textContaining('SIM', findRichText: true), findsNothing);
    });

    testWidgets('of a text to a group name everyone', (tester) async {
      final bench = Bench();
      bench.messages
        ..addSms(thread, 'Hello', type: 2, date: today())
        ..addSms(thread, 'Hello', type: 5, from: '111222333', date: today());
      await tester.openConversation(bench, numbers: [anna, '111222333']);
      await tester.choose('Hello', 'Details');
      expect(row('To: Anna Nowak ($anna), 111222333'), findsOneWidget);
      expect(row('Anna Nowak: Sent'), findsOneWidget);
      expect(row('111222333: Unsent'), findsOneWidget);
    });
  });
}
