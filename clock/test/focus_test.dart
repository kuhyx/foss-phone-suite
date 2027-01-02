// What a keyboard is on is never under the button in the corner.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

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
  setUp(FakePhone.new);

  testClock('alarms', (tester) async {
    await tester.open();
    await tester.send(alarms: [for (var i = 1; i <= 20; i++) alarm(id: i)]);
    await expectFocusClearOfButton(tester);
  });

  testClock('cities', (tester) async {
    await tester.open(
      args: ['world'],
      kept: {
        'cities': <String>[for (var i = 10; i < 30; i++) 'City $i|Asia/Tokyo'],
      },
    );
    await tester.send();
    await expectFocusClearOfButton(tester);
  });

  testClock('timers', (tester) async {
    await tester.open(args: ['timers']);
    await tester.send(
      timers: [for (var i = 1; i <= 20; i++) timer(id: i, left: const Duration(minutes: 2))],
    );
    await expectFocusClearOfButton(tester);
  });
}
