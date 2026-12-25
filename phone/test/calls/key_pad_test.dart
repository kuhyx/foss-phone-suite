import 'package:design_system/design_system.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/calls/key_pad.dart';

void main() {
  Future<void> show(WidgetTester tester, double height) => tester.pumpWidget(
    MaterialApp(
      theme: buildLightTheme(),
      home: Scaffold(
        body: Center(
          child: SizedBox(
            height: height,
            child: KeyPad(onKey: (_) {}),
          ),
        ),
      ),
    ),
  );

  Size key(WidgetTester tester) =>
      tester.getSize(find.widgetWithText(OutlinedButton, '7'));

  double words(WidgetTester tester) => tester
      .widget<RichText>(
        find.descendant(of: find.text('7'), matching: find.byType(RichText)),
      )
      .text
      .style!
      .fontSize!;

  testWidgets('keys with room are big ones', (tester) async {
    await show(tester, 320);
    expect(key(tester).height, greaterThanOrEqualTo(72));
    expect(words(tester), 20);
  });

  testWidgets('low keys are normal ones', (tester) async {
    await show(tester, 240);
    expect(key(tester).height, lessThan(72));
    expect(words(tester), 16);
  });
}
