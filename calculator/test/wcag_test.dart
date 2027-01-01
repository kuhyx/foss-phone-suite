// WCAG 2.2 level AAA on every screen and state of the app.
import 'package:design_system/testing.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuhy_calculator/main.dart' as app;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> open(WidgetTester tester, {Size size = const Size(400, 800)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await app.main();
    await tester.pumpAndSettle();
  }

  Future<void> press(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('the keys, a sum, an error and the scientific keys', (tester) async {
    await open(tester);
    await expectWcagAaa(tester);
    await press(tester, find.text('7'));
    await press(tester, find.text('+'));
    await press(tester, find.text('8'));
    await expectWcagAaa(tester);
    await press(tester, find.text('÷'));
    await press(tester, find.text('0'));
    await press(tester, find.text('='));
    await expectWcagAaa(tester);
    await press(tester, find.byTooltip('More'));
    await expectWcagAaa(tester);
  });

  testWidgets('a phone on its side', (tester) async {
    await open(tester, size: const Size(800, 400));
    await expectWcagAaa(tester);
  });

  testWidgets('history: empty, full and the question before clearing', (tester) async {
    await open(tester);
    await press(tester, find.byTooltip('History'));
    await expectWcagAaa(tester);
    SharedPreferences.setMockInitialValues({
      'history': ['7+8=15'],
    });
    await tester.pumpWidget(const SizedBox());
    await app.main();
    await tester.pumpAndSettle();
    await press(tester, find.byTooltip('History'));
    await expectWcagAaa(tester);
    await press(tester, find.byTooltip('Clear'));
    await expectWcagAaa(tester);
  });

  testWidgets('About and the licences', (tester) async {
    LicenseRegistry.addLicense(
      () => Stream.value(const LicenseEntryWithLineBreaks(['a_package'], 'Do as you like.')),
    );
    await open(tester);
    await press(tester, find.byTooltip('About'));
    await expectWcagAaa(tester);
    await press(tester, find.text('Licences'));
    await expectWcagAaa(tester);
    await press(tester, find.text('a_package'));
    await expectWcagAaa(tester);
  });
}
