import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/pump.dart';
import 'support/bench.dart';

const _answer = "I'll call you later.";

void main() {
  late Bench bench;

  /// What happened, in order: messages sent and the call declined.
  List<String> events() => [
    for (final entry in bench.sms.log)
      if (entry.startsWith('sendText') || entry == 'declined') entry,
  ];

  Future<void> ask(
    WidgetTester tester, {
    bool isDefault = true,
    Look look = Look.portrait,
  }) async {
    bench = Bench(isDefault: isDefault);
    bench.sms.threads[anna] = 7;
    await tester.openAction(
      bench.android,
      look: look,
      (context, services) => bench.messaging.declineWithText!(
        context,
        services,
        anna,
        decline: () => bench.sms.log.add('declined'),
      ),
    );
    await tester.tapText('go');
  }

  testWidgets('the answer is sent before the call is declined', (tester) async {
    await ask(tester);
    expect(events(), isEmpty);
    await tester.tapText(_answer);
    expect(events(), ['sendText 7 $anna "$_answer" null', 'declined']);
  });

  testWidgets('an answer of your own', (tester) async {
    await ask(tester);
    await tester.tapText('Write your own');
    await tester.enterText(find.byType(TextField), ' In a meeting ');
    await tester.pump();
    await tester.tapText('Send');
    expect(events(), ['sendText 7 $anna "In a meeting" null', 'declined']);
  });

  testWidgets('backing out leaves the call ringing', (tester) async {
    await ask(tester);
    await tester.tapOutside();
    await tester.tapText('go');
    await tester.tapText('Write your own');
    await tester.tapText('Cancel');
    expect(events(), isEmpty);
  });

  testWidgets('a call can be declined although the answer failed', (
    tester,
  ) async {
    await ask(tester);
    bench.sms.failing['sendText'] = 'The SIM card is missing.';
    await tester.tapText(_answer);
    expect(find.text('Answer not sent'), findsOneWidget);
    expect(find.textContaining('The SIM card is missing.'), findsOneWidget);
    expect(events(), isNot(contains('declined')));
    await tester.tapText('Decline anyway');
    expect(events().last, 'declined');
  });

  testWidgets('or the user goes back to the call', (tester) async {
    await ask(tester);
    bench.sms.failing['sendText'] = 'The SIM card is missing.';
    await tester.tapText(_answer);
    await tester.tapText('Back to the call');
    expect(events(), isNot(contains('declined')));
    expect(find.text('Answer not sent'), findsNothing);
  });

  testWidgets('a call that ended meanwhile is not declined', (tester) async {
    await ask(tester);
    bench.sms.failing['sendText'] = 'The SIM card is missing.';
    await tester.tapText(_answer);
    await tester.pumpWidget(const SizedBox());
    expect(events(), isNot(contains('declined')));
  });

  testWidgets('the last row stays clear of the navigation bar', (tester) async {
    await ask(tester);
    // The bar with three buttons is twice as high as the one for gestures.
    tester.view.padding = const FakeViewPadding(top: 32, bottom: 48);
    await tester.pumpAndSettle();
    final row = find.ancestor(
      of: find.text('Write your own'),
      matching: find.byType(ListTile),
    );
    final bar = tester.view.physicalSize.height - 48;
    expect(tester.getRect(row).bottom, lessThanOrEqualTo(bar));
  });

  testWidgets('another messages app gets the text to send', (tester) async {
    await ask(tester, isDefault: false);
    expect(
      find.text('Your messages app opens with the text. Send it there.'),
      findsOneWidget,
    );
    await tester.tapText(_answer);
    expect(
      bench.android.log.last,
      startsWith('openUri sms:%2B48600100200?body=I'),
    );
    expect(events(), ['declined']);
  });

  for (final look in Look.values) {
    testWidgets('the answers and the failure fit: ${look.name}', (
      tester,
    ) async {
      await ask(tester, look: look);
      bench.sms.failing['sendText'] = 'The SIM card is missing.';
      await tester.tapText(_answer);
      await tester.tapText('Back to the call');
      await tester.tapText('go');
      await tester.tapText('Write your own');
      expect(tester.takeException(), isNull);
    });
  }
}
