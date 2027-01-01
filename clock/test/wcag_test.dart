// WCAG 2.2 level AAA on every screen and state of the app.
import 'package:design_system/testing.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

void main() {
  late FakePhone phone;
  setUp(() => phone = FakePhone());

  Future<void> escape(WidgetTester tester) async {
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.settle();
  }

  Finder tab(String label) => find.descendant(of: find.byType(NavigationBar), matching: find.text(label));

  testClock('alarms: empty, the list, its menu and the delete question', (tester) async {
    phone.notifies = false;
    await tester.open();
    await tester.send();
    await expectWcagAaa(tester);
    await tester.send(
      alarms: [
        alarm(label: 'Work', days: 31, nextAt: start.add(const Duration(hours: 21))),
        alarm(id: 2, enabled: false),
      ],
    );
    await expectWcagAaa(tester);
    await tester.click(find.byType(PopupMenuButton<VoidCallback>).first);
    await expectWcagAaa(tester);
    await tester.click(find.text('Delete'));
    await expectWcagAaa(tester);
  });

  testClock('the alarm editor', (tester) async {
    await tester.open();
    await tester.send();
    await tester.click(find.byTooltip('Add'));
    await expectWcagAaa(tester);
    await tester.click(find.byTooltip('Snooze'));
    await expectWcagAaa(tester);
  });

  testClock('world clock and the search for a city', (tester) async {
    await tester.open(
      args: ['world'],
      kept: {
        'cities': <String>['Tokyo|Asia/Tokyo'],
      },
    );
    await tester.send();
    await expectWcagAaa(tester);
    await tester.click(find.byTooltip('Add'));
    await expectWcagAaa(tester);
    await tester.enterText(find.byType(TextField), 'tok');
    await tester.settle();
    await expectWcagAaa(tester);
  });

  testClock('timers: the keypad, the list and the keypad for one more', (tester) async {
    await tester.open(args: ['timers']);
    await tester.send();
    await expectWcagAaa(tester);
    await tester.click(find.widgetWithText(FloatingActionButton, '5'));
    await expectWcagAaa(tester);
    await tester.send(
      timers: [
        timer(label: 'Eggs', endsAt: start.add(const Duration(minutes: 3))),
        timer(id: 2, left: Duration.zero),
        timer(id: 3, left: const Duration(minutes: 2)),
      ],
    );
    await expectWcagAaa(tester);
    await tester.click(find.byTooltip('Add'));
    await expectWcagAaa(tester);
  });

  testClock('the stopwatch, running with laps', (tester) async {
    await tester.open();
    await tester.send();
    await tester.click(tab('Stopwatch'));
    await expectWcagAaa(tester);
    await tester.click(find.text('Start'));
    await tester.pump(const Duration(seconds: 2));
    await tester.click(find.text('Lap'));
    await tester.pump(const Duration(seconds: 3));
    await tester.click(find.text('Lap'));
    await expectWcagAaa(tester);
    await tester.click(find.text('Pause'));
    await expectWcagAaa(tester);
  });

  testClock('ringing, in the app and over the lock screen', (tester) async {
    await tester.open(args: ['ring']);
    await tester.send(ringing: [ring(label: 'Work')]);
    await expectWcagAaa(tester);
    await escape(tester);
  });
}
