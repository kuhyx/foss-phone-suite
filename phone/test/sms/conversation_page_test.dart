import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/pump.dart';
import 'conversation_support.dart';
import 'support/bench.dart';

/// "Message 1" is the oldest one, a minute apart.
void addMany(Bench bench, int count) {
  for (var i = 1; i <= count; i++) {
    bench.messages.addSms(thread, 'Message $i', date: today(i));
  }
}

final Finder list = find.byType(CustomScrollView);

void main() {
  testWidgets('messages are grouped by day, the newest at the bottom', (
    tester,
  ) async {
    final bench = Bench();
    bench.messages
      ..addSms(thread, 'Old', date: today().subtract(const Duration(days: 1)))
      ..addSms(thread, 'First', date: today())
      ..addSms(thread, 'Second', date: today(1));
    await tester.openConversation(bench);
    double y(String text) => tester.getCenter(find.text(text)).dy;
    final order = ['Yesterday', 'Old', 'Today', 'First', 'Second'].map(y);
    expect(order.toList(), order.toList()..sort());
    expect(find.text('Today'), findsOneWidget);
  });

  testWidgets('older messages come when scrolling up', (tester) async {
    final bench = Bench();
    addMany(bench, 130);
    await tester.openConversation(bench);
    expect(find.text('Message 130'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Message 1'),
      600,
      scrollable: find.descendant(of: list, matching: find.byType(Scrollable)),
    );
    expect(find.text('Message 1'), findsOneWidget);
  });

  testWidgets('a new message appears at the bottom', (tester) async {
    final bench = Bench();
    addMany(bench, 40);
    await tester.openConversation(bench);
    bench.messages.addSms(thread, 'News', date: today(200));
    await tester.storedMessagesChanged(bench);
    expect(find.text('News').hitTestable(), findsOneWidget);
    expect(find.byTooltip('Newest messages'), findsNothing);
  });

  testWidgets('news do not move what is being read', (tester) async {
    final bench = Bench();
    addMany(bench, 60);
    await tester.openConversation(bench);
    await tester.drag(list, const Offset(0, 1500));
    await tester.pumpAndSettle();
    final read = find.text('Message 28');
    final before = tester.getCenter(read);
    bench.messages.addSms(thread, 'News', date: today(200));
    await tester.storedMessagesChanged(bench);
    expect(tester.getCenter(read), before);
    bench.messages.addSms(thread, 'More', date: today(201));
    await tester.storedMessagesChanged(bench);
    expect(tester.getCenter(read), before);
    expect(find.text('New message'), findsOneWidget);
    await tester.tapTip('Newest messages');
    expect(find.text('More').hitTestable(), findsOneWidget);
    expect(find.text('New message'), findsNothing);
    expect(find.byTooltip('Newest messages'), findsNothing);
  });

  testWidgets('a sent message is shown, wherever one was reading', (
    tester,
  ) async {
    final bench = Bench();
    addMany(bench, 60);
    await tester.openConversation(bench);
    await tester.drag(list, const Offset(0, 1500));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Hello');
    await tester.pump();
    bench.messages.addSms(thread, 'Hello', type: 2, date: today(200));
    await tester.tapTip('Send');
    expect(find.text('Hello').hitTestable(), findsOneWidget);
  });

  group('a search hit', () {
    testWidgets('in the middle has messages on both sides', (tester) async {
      final bench = Bench();
      addMany(bench, 200);
      await tester.openConversation(bench, around: today(80));
      expect(find.text('Message 80').hitTestable(), findsOneWidget);
      expect(find.text('Message 79').hitTestable(), findsOneWidget);
      expect(find.text('Message 81').hitTestable(), findsOneWidget);
      // The button to the newest one has the one size of a floating button.
      expect(tester.getSize(find.byType(FloatingActionButton)).height, 56);
      await tester.tapTip('Newest messages');
      expect(find.text('Message 200').hitTestable(), findsOneWidget);
    });

    testWidgets('that is the newest message sits at the bottom', (
      tester,
    ) async {
      final bench = Bench();
      addMany(bench, 60);
      await tester.openConversation(bench, around: today(60));
      final bottom = tester.getBottomLeft(list).dy;
      final hit = tester.getBottomLeft(find.text('Message 60')).dy;
      expect(bottom - hit, inInclusiveRange(0, 80));
    });

    testWidgets('that is the first message leaves no hole above', (
      tester,
    ) async {
      final bench = Bench();
      addMany(bench, 60);
      await tester.openConversation(bench, around: today(1));
      final top = tester.getTopLeft(list).dy;
      expect(tester.getTopLeft(find.text('Message 1')).dy - top, lessThan(100));
    });
  });

  testWidgets('an empty conversation says so', (tester) async {
    await tester.openConversation(Bench());
    expect(find.text('No messages yet'), findsOneWidget);
  });

  testWidgets('messages that cannot be read are asked for again', (
    tester,
  ) async {
    final bench = Bench();
    addMany(bench, 1);
    bench.android.failing.add('query');
    await tester.openConversation(bench);
    expect(find.text('query failed'), findsOneWidget);
    bench.android.failing.clear();
    await tester.tapText('Try again');
    expect(find.text('Message 1'), findsOneWidget);
    // Later trouble keeps what is on the screen.
    bench.android.failing.add('query');
    await tester.storedMessagesChanged(bench);
    expect(find.text('Message 1'), findsOneWidget);
  });

  testWidgets('news during reading are read as well', (tester) async {
    final bench = Bench();
    addMany(bench, 1);
    await tester.openConversation(bench);
    final slow = Completer<void>();
    bench.android.waitFor['query'] = slow.future;
    bench.sms.changeController.add(null);
    await tester.pump();
    final reads = bench.messages.queries.length;
    bench.sms.changeController.add(null);
    slow.complete();
    await tester.pumpAndSettle();
    expect(bench.messages.queries.length, greaterThan(reads));
  });

  testWidgets('a page closed while it is reading stays quiet', (tester) async {
    final bench = Bench();
    await tester.openConversation(bench);
    final slow = Completer<void>();
    bench.android.waitFor['query'] = slow.future;
    bench.sms.changeController.add(null);
    await tester.pumpWidget(const SizedBox());
    slow.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('senders in a group are named once in a row', (tester) async {
    final bench = Bench();
    bench.messages
      ..addSms(thread, 'One', date: today())
      ..addSms(thread, 'Two', date: today(1))
      ..addSms(thread, 'Three', from: '+48111222333', date: today(2))
      ..addSms(thread, 'Four', type: 2, date: today(3));
    await tester.openConversation(bench, numbers: [anna, '+48111222333']);
    expect(find.text('Anna Nowak'), findsOneWidget);
    expect(find.text('+48111222333'), findsOneWidget);
  });

  testWidgets('one can write in landscape with the keyboard open', (
    tester,
  ) async {
    final bench = Bench();
    addMany(bench, 3);
    for (final look in [Look.landscape, Look.largeLandscape]) {
      await tester.openConversation(bench, look: look);
      tester.view.viewInsets = const FakeViewPadding(bottom: 230);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Hello');
      await tester.pumpAndSettle();
      expect(find.byTooltip('Send').hitTestable(), findsOneWidget);
    }
  });

  for (final look in Look.values) {
    testWidgets('it fits in ${look.name}', (tester) async {
      final bench = Bench();
      addMany(bench, 3);
      bench.messages.addSms(
        thread,
        'A long text about nothing much, with a link https://kuhy.eu/some/path '
        'and a number +48 600 100 200, code 123456. ',
        type: 5,
        error: 4,
        date: today(9),
      );
      await tester.openConversation(bench, look: look);
      expect(find.textContaining('A long text'), findsOneWidget);
    });
  }
}
