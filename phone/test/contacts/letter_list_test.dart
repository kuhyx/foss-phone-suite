import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/contacts/letter_list.dart';

import '../support/fake_android.dart';
import '../support/pump.dart';

void main() {
  // A favourite on top, then 20 names for each letter, sorted.
  final names = [
    'Zoe',
    for (final letter in ['A', 'Ł', 'Z'])
      for (var i = 10; i < 30; i++) '$letter$i',
  ];

  Future<void> show(
    WidgetTester tester,
    List<String> names, {
    Look look = Look.portrait,
  }) => tester.open(
    FakeAndroid(),
    (services) => Scaffold(
      body: LetterList(
        names: names,
        skip: 1,
        itemBuilder: (context, i) => ListTile(title: Text(names[i])),
      ),
    ),
    look: look,
  );

  testWidgets('a letter jumps to the first name filed under it', (
    tester,
  ) async {
    await show(tester, names);
    expect(find.text('Ł10'), findsNothing);
    await tester.tap(find.text('L'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Ł10')).dy, lessThan(100));
    expect(find.text('A29'), findsNothing);
  });

  testWidgets('the last letter shows the end, not the favourite', (
    tester,
  ) async {
    await show(tester, names);
    await tester.tap(find.text('Z'));
    await tester.pumpAndSettle();
    expect(find.text('Z10'), findsOneWidget);
    expect(find.text('Zoe'), findsNothing);
  });

  testWidgets('dragging along the letters scrolls, also past the ends', (
    tester,
  ) async {
    await show(tester, names);
    final finger = await tester.startGesture(tester.getCenter(find.text('A')));
    await finger.moveBy(const Offset(0, 30));
    await finger.moveBy(const Offset(0, 300));
    await tester.pumpAndSettle();
    expect(find.text('Z10'), findsOneWidget);
    await finger.moveBy(const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(find.text('A10'), findsOneWidget);
    await finger.up();
  });

  testWidgets('the keyboard goes from letter to letter', (tester) async {
    await show(tester, names);
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    double top(String name) => tester.getTopLeft(find.text(name)).dy;

    Focus.of(tester.element(find.text('L'))).requestFocus();
    await tester.pump();
    // Down to A, past the favourite, then on to L.
    await press(LogicalKeyboardKey.arrowDown);
    expect(find.text('Zoe'), findsNothing);
    await press(LogicalKeyboardKey.arrowDown);
    expect(top('Ł10'), lessThan(100));
    await press(LogicalKeyboardKey.arrowUp);
    expect(top('A10'), lessThan(100));
    await press(LogicalKeyboardKey.enter);
    expect(top('Ł10'), lessThan(100));
  });

  testWidgets('one letter needs no scroller', (tester) async {
    await show(tester, ['Anna', 'Ala', 'Adam']);
    expect(find.bySemanticsLabel('Jump to letter'), findsNothing);
  });

  testWidgets('many letters fit on a low screen', (tester) async {
    await show(tester, [
      for (var i = 0; i < 26; i++) String.fromCharCode(65 + i) * 3,
    ], look: Look.largeLandscape);
    expect(find.text('B').hitTestable(), findsOneWidget);
    expect(tester.getBottomLeft(find.text('Z')).dy, lessThanOrEqualTo(411));
  });
}
