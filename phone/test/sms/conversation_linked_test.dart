import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/pump.dart';
import 'conversation_support.dart';
import 'support/bench.dart';

/// A conversation while Google Messages is the messages app and linked.
void main() {
  late Bench bench;

  setUp(() {
    bench = Bench(isDefault: false, isPaired: true);
    bench.messages.addThread(thread, [anna]);
  });

  testWidgets('Google Messages is told once what was read', (tester) async {
    bench.messages.addSms(thread, 'Old', date: today());
    await tester.openConversation(bench);
    expect(bench.relay.log, isEmpty);
    bench.messages.addSms(thread, 'News', unread: true, date: today(1));
    await tester.storedMessagesChanged(bench);
    await tester.storedMessagesChanged(bench);
    expect(bench.relay.log, ['markRead $anna']);
    expect(bench.sms.log, contains('clearNotification $thread'));
  });

  testWidgets('a message is deleted through Google Messages', (tester) async {
    bench.messages.addSms(thread, 'Hello', date: today());
    await tester.openConversation(bench);
    await tester.choose('Hello', 'Delete');
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(bench.relay.log, ['deleteMessage $anna "Hello"']);
    expect(bench.android.ops, isEmpty);
  });

  testWidgets('so is the conversation', (tester) async {
    bench.messages.addSms(thread, 'Hello', date: today());
    await tester.openConversation(bench);
    await tester.tapTip('More');
    await tester.tapText('Delete conversation');
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(bench.relay.log, ['deleteThread $anna']);
    expect(bench.sms.log, contains('clearNotification $thread'));
    expect(bench.android.ops, isEmpty);
  });

  group('a message that was not sent', () {
    setUp(() => bench.messages.addSms(thread, 'Hi', type: 5, date: today()));

    testWidgets('is sent anew, and the failed one goes', (tester) async {
      await tester.openConversation(bench);
      await tester.tapText('Try again');
      expect(bench.relay.log, [
        'send $anna "Hi" []',
        'deleteMessage $anna "Hi"',
      ]);
    });

    testWidgets('stays when it cannot be sent again', (tester) async {
      bench.relay.failing['send'] = ('offline', 'There is no internet.');
      await tester.openConversation(bench);
      await tester.tapText('Try again');
      expect(
        find.text('Could not send the message. There is no internet.'),
        findsOneWidget,
      );
      expect(bench.relay.log, ['send $anna "Hi" []']);
    });

    testWidgets('says when only the failed one stays', (tester) async {
      bench.relay.failing['deleteMessage'] = ('not_found', 'It is not there.');
      await tester.openConversation(bench);
      await tester.tapText('Try again');
      expect(
        find.text('Could not remove the failed message. It is not there.'),
        findsOneWidget,
      );
    });
  });

  testWidgets('a chat message says what it is', (tester) async {
    bench.messages.addMms(
      thread,
      [('text/plain', 'Hello')],
      transaction: 'proto:CgASAA',
      date: today(),
    );
    await tester.openConversation(bench);
    await tester.choose('Hello', 'Details');
    expect(
      find.text('Type: Chat message (RCS)', findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets('Google Messages downloads what is announced', (tester) async {
    bench.messages.addMms(thread, [], messageType: 130, date: today());
    await tester.openConversation(bench);
    expect(find.text('Message not downloaded'), findsOneWidget);
    expect(find.text('Download'), findsNothing);
  });
}
