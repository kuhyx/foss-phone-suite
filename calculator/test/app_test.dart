import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuhy_calculator/main.dart' as app;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Finder key(String label) => find.widgetWithText(InkWell, label);
  String line(WidgetTester tester) => tester.widget<TextField>(find.byType(TextField)).controller!.text;

  Future<void> open(WidgetTester tester, {Size size = const Size(400, 800)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await app.main();
    await tester.pumpAndSettle();
  }

  testWidgets('every key stands out from its background', (tester) async {
    await open(tester);
    for (final label in ['7', '÷', '( )', '%', 'AC', '=']) {
      final text = tester.widget<Text>(find.text(label)).style!.color!.computeLuminance();
      final back = tester
          .widget<Material>(find.ancestor(of: find.text(label), matching: find.byType(Material)).first)
          .color!
          .computeLuminance();
      expect((max(text, back) + 0.05) / (min(text, back) + 0.05), greaterThan(4.5), reason: label);
    }
  });

  testWidgets('works out a sum, copies the preview and shows errors', (tester) async {
    final copied = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add(call.arguments);
      return null;
    });
    await open(tester);
    for (final label in ['( )', '2', '−', '5', '( )', '×', '3']) {
      await tester.tap(key(label));
    }
    await tester.pump();
    expect(line(tester), '(2−5)×3');
    await tester.longPress(find.text('−9'));
    await tester.pump();
    expect(copied, [
      {'text': '-9'},
    ]);
    expect(find.text('Copied −9'), findsOneWidget);
    await tester.tap(key('='));
    await tester.pump();
    expect(line(tester), '−9');
    await tester.tap(key('AC'));
    for (final label in ['8', '÷', '0', '=']) {
      await tester.tap(key(label));
    }
    await tester.pump();
    expect(find.text("Can't divide by 0"), findsOneWidget);
    await tester.tap(find.byIcon(Icons.backspace_outlined));
    await tester.pump();
    expect(line(tester), '8÷');
  });

  testWidgets('types where the line was tapped', (tester) async {
    await open(tester);
    await tester.tap(key('1'));
    await tester.tap(key('3'));
    await tester.pump();
    tester.widget<TextField>(find.byType(TextField)).controller!.selection = const TextSelection.collapsed(
      offset: 1,
    );
    await tester.tap(key('2'));
    await tester.pump();
    expect(line(tester), '123');
  });

  testWidgets('scientific keys open in portrait and always show in landscape', (tester) async {
    await open(tester);
    expect(key('sin'), findsNothing);
    await tester.tap(find.byTooltip('More keys'));
    await tester.pumpAndSettle();
    await tester.tap(key('sin'));
    await tester.tap(key('9'));
    await tester.tap(key('0'));
    await tester.pump();
    expect(find.text('1'), findsNWidgets(2));
    await tester.tap(find.text('DEG'));
    await tester.pump();
    expect(find.text('0.893996663601'), findsOneWidget);
    tester.view.physicalSize = const Size(800, 400);
    await tester.pumpAndSettle();
    expect(key('sin'), findsOneWidget);
    expect(find.byTooltip('Fewer keys'), findsNothing);
  });

  testWidgets('history reuses a result and can be cleared', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip('History'));
    await tester.pumpAndSettle();
    expect(find.text('No history yet'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    for (final label in ['6', '×', '7', '=', 'AC', '1', '+']) {
      await tester.tap(key(label));
    }
    await tester.tap(find.byTooltip('History'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('42'));
    await tester.pumpAndSettle();
    expect(line(tester), '1+42');
    await tester.tap(find.byTooltip('History'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Clear history'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    expect(find.text('No history yet'), findsOneWidget);
  });
}
