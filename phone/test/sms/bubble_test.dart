import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:suite_phone/contacts/edit_page.dart';

import '../support/pump.dart';
import 'conversation_support.dart';
import 'support/bench.dart';

void main() {
  testWidgets('own messages say what became of them', (tester) async {
    final bench = Bench();
    bench.messages
      ..addSms(thread, 'One', type: 2, date: today())
      ..addSms(thread, 'Two', type: 2, status: 0, date: today(1))
      ..addSms(thread, 'Three', type: 2, status: 64, date: today(2))
      ..addSms(thread, 'Four', type: 4, date: DateTime.now())
      ..addSms(thread, 'Five', date: today(4));
    await tester.openConversation(bench);
    expect(find.textContaining('Sent'), findsOneWidget);
    expect(find.textContaining('Delivered'), findsOneWidget);
    expect(find.textContaining('Not delivered'), findsOneWidget);
    expect(find.textContaining('Sending…'), findsOneWidget);
    expect(find.textContaining('Received'), findsNothing);
  });

  group('a message that was not sent', () {
    testWidgets('is sent again, once for two taps', (tester) async {
      final bench = Bench();
      final id = bench.messages.addSms(
        thread,
        'Hello',
        type: 5,
        error: 4,
        date: today(),
      );
      await tester.openConversation(bench);
      expect(find.textContaining('Not sent: no network'), findsOneWidget);
      final slow = Completer<void>();
      bench.android.waitFor['query'] = slow.future;
      await tester.tap(find.text('Try again'));
      await tester.pump();
      bench.messages.sms.single['type'] = 2;
      await tester.tap(find.text('Try again'));
      slow.complete();
      await tester.pumpAndSettle();
      final retries = bench.sms.log.where((line) => line.startsWith('retry'));
      expect(retries, ['retry content://sms/$id']);
      expect(find.text('Try again'), findsNothing);
    });

    testWidgets('says when it cannot be sent again', (tester) async {
      final bench = Bench();
      bench.messages.addSms(thread, 'Hello', type: 5, date: today());
      bench.sms.failing['retry'] = 'No SIM card.';
      await tester.openConversation(bench);
      await tester.tapText('Try again');
      expect(find.textContaining('No SIM card.'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    });
  });

  testWidgets('a received code is copied with one tap', (tester) async {
    final copied = tester.watchClipboard();
    final bench = Bench();
    bench.messages
      ..addSms(thread, 'Your code is 123456', date: today())
      ..addSms(thread, 'My code is 654321', type: 2, date: today(1));
    await tester.openConversation(bench);
    expect(find.text('Copy 654321'), findsNothing);
    await tester.tapText('Copy 123456');
    expect(copied, ['123456']);
  });

  testWidgets('a link opens, also after the text changed', (tester) async {
    final bench = Bench();
    bench.messages.addSms(thread, 'See https://kuhy.eu/a', date: today());
    await tester.openConversation(bench);
    await tester.tapOnText(find.textRange.ofSubstring('kuhy.eu/a'));
    expect(bench.android.log, contains('openUri https://kuhy.eu/a'));
    bench.messages.sms.single['body'] = 'See https://kuhy.eu/b';
    await tester.storedMessagesChanged(bench);
    await tester.tapOnText(find.textRange.ofSubstring('kuhy.eu/b'));
    expect(bench.android.log, contains('openUri https://kuhy.eu/b'));
    bench.android.failing.add('openUri');
    await tester.tapOnText(find.textRange.ofSubstring('kuhy.eu/b'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not open the link'), findsOneWidget);
  });

  group('a phone number', () {
    Future<Bench> tapNumber(WidgetTester tester, String number) async {
      final bench = Bench();
      bench.messages.addSms(thread, 'Ask $number today', date: today());
      await tester.openConversation(bench);
      await tester.tapOnText(find.textRange.ofSubstring(number));
      await tester.pumpAndSettle();
      return bench;
    }

    testWidgets('is called', (tester) async {
      final bench = await tapNumber(tester, '+48 111 222 333');
      await tester.tapText('Call');
      expect(bench.android.log.join(), contains('48111222333'));
    });

    testWidgets('is written to', (tester) async {
      final bench = await tapNumber(tester, '+48 111 222 333');
      await tester.tapText('Send message');
      expect(bench.sms.log, contains('threadFor +48111222333'));
    });

    testWidgets('is copied', (tester) async {
      final copied = tester.watchClipboard();
      await tapNumber(tester, '+48 111 222 333');
      await tester.tapText('Copy number');
      expect(copied, ['+48111222333']);
    });

    testWidgets('is added to contacts', (tester) async {
      await tapNumber(tester, '+48 111 222 333');
      await tester.tapText('Add to contacts');
      expect(find.byType(EditPage), findsOneWidget);
    });

    testWidgets('of a contact is named', (tester) async {
      await tapNumber(tester, '+48 700 200 300');
      expect(find.text('Add to contacts'), findsNothing);
      expect(find.text('Łukasz'), findsOneWidget);
    });
  });

  testWidgets('a message without text says so', (tester) async {
    final bench = Bench();
    bench.messages.addSms(thread, '', date: today());
    await tester.openConversation(bench);
    expect(find.text('No text'), findsOneWidget);
  });
}
