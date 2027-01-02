// What a keyboard is on is never under what floats over the page.
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/calls/call_log_page.dart';
import 'package:suite_phone/contacts/blocked_page.dart';
import 'package:suite_phone/contacts/blocked_store.dart';
import 'package:suite_phone/contacts/contacts_page.dart';
import 'package:suite_phone/contacts/directory.dart';
import 'package:suite_phone/sms/conversation_page.dart';

import '../sms/support/bench.dart';
import '../support/fake_android.dart';
import '../support/pump.dart';
import '../support/sample.dart';

/// WCAG 2.4.12: nothing of a row that a keyboard is on lies under a button
/// that floats over the page.
Future<void> expectFocusClearOfButton(WidgetTester tester) async {
  expect(find.byType(FloatingActionButton), findsOneWidget);
  final under = <String>{};
  for (var i = 0; i < 100; i++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    final focus = primaryFocus!;
    // Only rows of a list: the corner's own buttons are on top.
    if (Scrollable.maybeOf(focus.context!) == null) {
      continue;
    }
    final corner = tester
        .widgetList<Scaffold>(find.byType(Scaffold))
        .map((page) => page.floatingActionButton);
    final floating = find.byWidgetPredicate(
      (widget) => widget is FloatingActionButton || corner.contains(widget),
    );
    for (var j = 0; j < floating.evaluate().length; j++) {
      if (focus.rect.overlaps(tester.getRect(floating.at(j)))) {
        under.add('${focus.rect}');
      }
    }
  }
  expect(under, isEmpty);
}

void main() {
  FakeAndroid full() => FakeAndroid()
    ..sampleContacts()
    ..sampleCalls()
    ..isDialer = true
    ..tables[blockedUri] = [
      for (var i = 10; i < 40; i++) {'_id': i, 'original_number': '700 800 $i'},
    ]
    ..granted.addAll([readContacts, writeContacts, readCallLog, writeCallLog]);

  testWidgets('calls', (tester) async {
    await tester.open(
      full(),
      (s) => CallLogPage(services: s),
      look: Look.landscape,
    );
    await expectFocusClearOfButton(tester);
  });

  testWidgets('contacts', (tester) async {
    await tester.open(
      full(),
      (s) => ContactsPage(services: s),
      look: Look.landscape,
    );
    await expectFocusClearOfButton(tester);
  });

  testWidgets('blocked numbers', (tester) async {
    await tester.open(full(), (s) => BlockedPage(services: s));
    await expectFocusClearOfButton(tester);
  });

  testWidgets('conversations', (tester) async {
    final bench = Bench(isDefault: false);
    for (var i = 1; i <= 30; i++) {
      bench.messages.addThread(i, [anna], snippet: 'Hi $i');
    }
    await tester.openInbox(bench);
    await expectFocusClearOfButton(tester);
  });

  testWidgets('a conversation read from further up', (tester) async {
    final bench = Bench(isDefault: false);
    bench.messages.addThread(7, [anna], snippet: 'Hi');
    for (var i = 0; i < 40; i++) {
      bench.messages.addSms(
        7,
        'Page https://example.com/$i',
        type: i.isEven ? 1 : 2,
      );
    }
    await tester.openSms(
      bench,
      (sms) => ConversationPage(sms: sms, threadId: 7, numbers: const [anna]),
    );
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 600));
    await tester.pumpAndSettle();
    await expectFocusClearOfButton(tester);
  });

  testWidgets('conversations under the search field', (tester) async {
    final bench = Bench(isDefault: false);
    for (var i = 1; i <= 60; i++) {
      bench.messages.addThread(i, [anna], snippet: 'Hi $i');
    }
    await tester.openInbox(bench);
    final header = find.descendant(
      of: find.byType(SliverFloatingHeader),
      matching: find.byType(ColoredBox),
    );
    for (var i = 0; i < 45; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
    }
    Future<void> back(int times) async {
      for (var i = 0; i < times; i++) {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pumpAndSettle();
        final focus = primaryFocus!.context!;
        if (header.evaluate().isEmpty ||
            focus.findAncestorWidgetOfExactType<SliverFloatingHeader>() !=
                null) {
          continue;
        }
        final under = tester.getRect(header.first);
        expect(primaryFocus!.rect.overlaps(under), isFalse);
      }
    }

    await back(8);
    // A wheel brings the field back over the rows.
    await tester.sendEventToBinding(
      const PointerScrollEvent(
        position: Offset(200, 400),
        scrollDelta: Offset(0, -87),
      ),
    );
    await tester.pumpAndSettle();
    expect(header, findsWidgets);
    await back(9);
  });
}
