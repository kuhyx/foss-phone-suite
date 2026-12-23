import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:suite_phone/sms/conversation_page.dart';

import '../support/pump.dart';
import 'conversation_support.dart';
import 'support/bench.dart';

/// How often the conversation was marked as read.
int marked(Bench bench) =>
    bench.sms.log.where((line) => line == 'clearNotification $thread').length;

/// The conversation Android was last told about.
String told(Bench bench) =>
    bench.sms.log.lastWhere((line) => line.startsWith('setOpenThread'));

void main() {
  testWidgets('new messages of the open conversation are not announced', (
    tester,
  ) async {
    final bench = Bench();
    final sms = await tester.openConversation(bench);
    expect(told(bench), 'setOpenThread $thread');
    final context = tester.element(find.byType(ConversationPage));
    pushPage(context, const SizedBox()).ignore();
    await tester.pumpAndSettle();
    expect(told(bench), 'setOpenThread null');
    Navigator.pop(context);
    await tester.pumpAndSettle();
    expect(told(bench), 'setOpenThread $thread');
    await tester.pumpWidget(const SizedBox());
    expect(told(bench), 'setOpenThread null');
    expect(sms.isOpen(thread), isFalse);
  });

  testWidgets('closing a second page of a conversation keeps it open below', (
    tester,
  ) async {
    final bench = Bench();
    final sms = await tester.openConversation(bench);
    final context = tester.element(find.byType(ConversationPage));
    pushPage(
      context,
      ConversationPage(sms: sms, threadId: thread, numbers: const [anna]),
    ).ignore();
    await tester.pumpAndSettle();
    expect(sms.isOpen(thread), isTrue);
    Navigator.pop(context);
    await tester.pumpAndSettle();
    expect(sms.isOpen(thread), isTrue);
    expect(told(bench), 'setOpenThread $thread');
  });

  testWidgets('a conversation stays open behind the menu of a message', (
    tester,
  ) async {
    final bench = Bench();
    bench.messages.addSms(thread, 'Hello', date: today());
    final sms = await tester.openConversation(bench);
    expect(marked(bench), 1);
    await tester.longPress(find.text('Hello'));
    await tester.pumpAndSettle();
    expect(find.text('Copy text'), findsOneWidget);
    expect(sms.isOpen(thread), isTrue);
    bench.messages.addSms(thread, 'News', unread: true, date: today());
    await tester.storedMessagesChanged(bench);
    expect(marked(bench), 2);
    await tester.tapText('Copy text');
    expect(sms.isOpen(thread), isTrue);
    expect(marked(bench), 2);
  });

  testWidgets('messages on the screen are marked as read, once each', (
    tester,
  ) async {
    final bench = Bench();
    await tester.openConversation(bench);
    expect(marked(bench), 1);
    bench.messages.addSms(thread, 'News', unread: true, date: today());
    await tester.storedMessagesChanged(bench);
    expect(marked(bench), 2);
    await tester.storedMessagesChanged(bench);
    expect(marked(bench), 2);
  });

  testWidgets('messages that came unseen are read on return', (tester) async {
    final bench = Bench();
    await tester.openConversation(bench);
    final binding = tester.binding;
    [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ].forEach(binding.handleAppLifecycleStateChanged);
    bench.messages.addSms(thread, 'News', unread: true, date: today());
    bench.sms.changeController.add(null);
    await tester.pump(const Duration(seconds: 1));
    expect(marked(bench), 1);
    [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ].forEach(binding.handleAppLifecycleStateChanged);
    await tester.pumpAndSettle();
    expect(marked(bench), greaterThan(1));
  });

  testWidgets('only the default app marks messages as read', (tester) async {
    final bench = Bench(isDefault: false);
    bench.messages.addSms(thread, 'News', unread: true, date: today());
    final sms = await tester.openConversation(bench);
    expect(marked(bench), 0);
    await sms.becomeDefault();
    await tester.pumpAndSettle();
    expect(marked(bench), 1);
  });

  testWidgets('a conversation that cannot be marked as read stays usable', (
    tester,
  ) async {
    final bench = Bench();
    bench.sms.failing['clearNotification'] = 'no';
    bench.messages.addSms(thread, 'News', unread: true, date: today());
    await tester.openConversation(bench);
    expect(find.text('News'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
