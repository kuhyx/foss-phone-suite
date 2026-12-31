import 'package:design_system/design_system.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuhy_clock/src/timer_keypad.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

void main() {
  late FakePhone phone;
  setUp(() => phone = FakePhone());

  Finder keypad(String text) => find.widgetWithText(FloatingActionButton, text);
  FilledButton filled(WidgetTester tester) => tester.widget(find.bySubtype<FilledButton>());

  testClock('sets a timer on the keypad', (tester) async {
    await tester.open();
    await tester.send();
    await tester.click(find.text('Timers'));
    expect(filled(tester).enabled, isFalse);
    expect(tester.getSize(keypad('7')).height, 68, reason: 'the key fills its 72 px cell');
    final seven = find.descendant(of: find.text('7'), matching: find.byType(RichText));
    expect(tester.widget<RichText>(seven).text.style!.fontSize, AppTextSize.title);
    await tester.click(keypad('0'));
    for (final digit in ['1', '2', '3', '4', '00', '5']) {
      await tester.click(keypad(digit));
    }
    expect(find.text('12h 34m 00s'), findsOneWidget, reason: 'no room for the 5');
    await tester.click(find.byTooltip('Delete'));
    expect(find.text('01h 23m 40s'), findsOneWidget);
    await tester.longPress(find.byTooltip('Delete'));
    await tester.settle();
    expect(find.text('00h 00m 00s'), findsOneWidget);
    await tester.click(keypad('9'));
    await tester.click(keypad('0'));
    await tester.enterText(find.byType(TextField), ' Eggs ');
    await tester.click(find.text('Start 1 min 30 s'));
    expect(phone.calls.last, 'startTimer {lengthMs: 90000, label: Eggs}');
  });

  testClock('counts down, pauses, extends, resets and deletes timers', (tester) async {
    await tester.open();
    await tester.send(
      timers: [
        timer(endsAt: start.add(const Duration(minutes: 2)), label: 'Eggs'),
        timer(id: 2, left: const Duration(minutes: 1)),
        timer(id: 3, left: Duration.zero, label: 'Tea'),
        timer(id: 4, minutes: 90),
      ],
    );
    await tester.click(find.text('Timers'));
    expect(find.text('Eggs · 5 min'), findsOneWidget);
    expect(find.text('01:00'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
    expect(find.text('Resume'), findsOneWidget);
    await tester.pump(const Duration(seconds: 60));
    expect(find.textContaining(RegExp(r'^00:5\d$')), findsOneWidget);

    Future<void> act(Finder finder, String method, int id) async {
      await tester.ensureVisible(finder);
      await tester.settle();
      await tester.click(finder);
      expect(phone.calls.last, '$method {id: $id}');
    }

    await act(find.text('Pause'), 'pauseTimer', 1);
    await act(find.text('Resume'), 'resumeTimer', 2);
    await act(find.text('+1 min').first, 'extendTimer', 1);
    await act(find.text('Reset').first, 'resetTimer', 1);
    await act(find.byTooltip('Delete Eggs'), 'deleteTimer', 1);
    await act(find.byTooltip('Delete 5 min'), 'deleteTimer', 2);

    await tester.send(timers: [timer()]);
    await tester.click(find.byTooltip('Add'));
    await tester.click(keypad('7'));
    await tester.click(find.text('Start 7 s'));
    expect(phone.calls.last, 'startTimer {lengthMs: 7000, label: }');
    expect(find.byType(TimerKeypad), findsNothing);
  });

  testClock('the stopwatch runs on, also while the app is closed', (tester) async {
    await tester.open();
    await tester.send();
    await tester.click(find.text('Stopwatch'));
    expect(find.text('00:00.00'), findsOneWidget);
    expect(tester.widget<OutlinedButton>(find.byType(OutlinedButton)).enabled, isFalse);
    await tester.tap(find.text('Start'));
    await tester.pump(const Duration(seconds: 10));
    expect(find.text('00:10.00'), findsOneWidget);

    await tester.tap(find.text('Lap'));
    await tester.pump(const Duration(seconds: 3));
    await tester.tap(find.text('Lap'));
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('fastest'), findsNothing);
    await tester.tap(find.text('Lap'));
    await tester.pump();
    expect(find.text('00:03.00'), findsOneWidget);
    expect(find.descendant(of: find.widgetWithText(ListTile, 'fastest'), matching: find.text('2')), findsOne);
    expect(find.descendant(of: find.widgetWithText(ListTile, 'slowest'), matching: find.text('1')), findsOne);

    await tester.sleep();
    await tester.pump(const Duration(minutes: 1));
    await tester.wake();
    await tester.tap(find.text('Pause'));
    await tester.settle();
    final paused = find.textContaining(RegExp(r'^01:1[89]\.\d\d$'));
    expect(paused, findsOneWidget);
    final text = tester.widget<Text>(paused).data!;
    await tester.pump(const Duration(minutes: 1));
    expect(find.text(text), findsOneWidget);

    await tester.tap(find.text('Resume'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(text), findsNothing);
    await tester.click(find.text('Pause'));
    await tester.click(find.text('Reset'));
    expect(find.text('00:00.00'), findsOneWidget);
    expect(find.byType(ListTile), findsNothing);
  });

  testClock('keeps the cities of the world clock', (tester) async {
    await tester.open(
      kept: {
        'cities': ['Tokyo|Asia/Tokyo', 'New York|America/New_York'],
      },
    );
    await tester.send();
    await tester.click(find.text('World'));
    expect(find.text('09:30'), findsOneWidget);
    expect(find.textContaining(RegExp('^Here, ')), findsOneWidget);

    Future<void> search(String text) async {
      await tester.click(find.byTooltip('Add'));
      await tester.enterText(find.byType(TextField), text);
      await tester.settle();
    }

    // No search is ever empty, and a slip of the finger finds the city.
    await search('zzzzzz');
    expect(find.byType(ListTile), findsWidgets);
    await tester.enterText(find.byType(TextField), 'lizbon');
    await tester.settle();
    expect(
      tester.widget<ListTile>(find.byType(ListTile).first).title,
      isA<Text>().having((t) => t.data, 'city', 'Lisbon'),
    );
    await tester.click(find.byTooltip('Clear'));
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.settle();
    await tester.click(find.byType(BackButton));

    await search('bost');
    await tester.click(find.text('Boston'));
    await search('tokyo');
    await tester.click(find.widgetWithText(ListTile, 'Tokyo'));

    // From west to east, and by name where the time is the same.
    final names = ['Boston', 'New York', 'Tokyo'];
    final heights = [for (final name in names) tester.getTopLeft(find.text(name)).dy];
    expect(heights, [...heights]..sort());
    expect(find.text('Tokyo'), findsOneWidget);

    await tester.click(find.byTooltip('Remove New York'));
    expect(find.text('New York'), findsNothing);
    await tester.click(find.text('Alarms'));
    await tester.click(find.text('World'));
    expect(find.text('Boston'), findsOneWidget);
    expect(find.text('New York'), findsNothing);
  });
}
