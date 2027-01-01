// WCAG 2.2 level AAA on every screen and state of the app.
import 'package:design_system/testing.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuhy_diagnostics/src/check.dart';

import 'fake_phone.dart';

void main() {
  useFakePhone();

  testWidgets('the list: untested, then with results, and the questions about them', (tester) async {
    await open(tester);
    await expectWcagAaa(tester);
    phone.broken['battery'] = PlatformException(code: 'failed', message: 'It is on fire');
    phone.radios['nfc'] = 'absent';
    await tap(tester, '✋ Manual');
    await tester.tap(find.textContaining('Start ('));
    await tester.pumpAndSettle();
    await expectWcagAaa(tester);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await expectWcagAaa(tester);
    await tester.tap(find.byTooltip('Clear'));
    await tester.pumpAndSettle();
    await expectWcagAaa(tester);
  });

  for (final check in Check.values.where((check) => check.handsOn)) {
    testWidgets('the page of ${check.title}', (tester) async {
      await open(tester);
      tester.view.physicalSize = const Size(400, 800);
      await tester.pumpAndSettle();
      await tester.ensureVisible(row(check));
      await tester.pumpAndSettle();
      await tester.tap(row(check));
      for (var frame = 0; frame < 10; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await expectWcagAaa(tester);
      await tester.binding.handlePopRoute();
      // A sensor that was being read answers after the page is gone.
      for (var frame = 0; frame < 5; frame++) {
        await tester.pump(const Duration(seconds: 1));
      }
    });
  }

  testWidgets('the display check: a colour answers a key, then asks', (tester) async {
    await start(tester, Check.display);
    await tap(tester, 'Start');
    await expectWcagAaa(tester);
    for (var i = 0; i < 6; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
    }
    expect(find.text('Again'), findsOne);
    await expectWcagAaa(tester);
  });
}
