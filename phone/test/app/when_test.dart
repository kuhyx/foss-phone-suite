import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/when.dart';
import 'package:suite_phone/calls/call_log_store.dart';

void main() {
  final now = DateTime(2026, 12, 23, 9);

  test('names days the way people do', () {
    expect(dayName(DateTime(2026, 12, 23, 0, 1), now), 'Today');
    expect(dayName(DateTime(2026, 12, 22, 23, 59), now), 'Yesterday');
    expect(dayName(DateTime(2026, 12, 21), now), 'Mon 21 Dec');
    expect(dayName(DateTime(2025, 1, 5), now), 'Sun 5 Jan 2025');
  });

  test('yesterday is yesterday when the clocks change', () {
    expect(
      dayName(DateTime(2026, 3, 28), DateTime(2026, 3, 29, 12)),
      'Yesterday',
    );
    expect(
      dayName(DateTime(2026, 3, 29), DateTime(2026, 3, 30, 12)),
      'Yesterday',
    );
    expect(
      dayName(DateTime(2026, 10, 25), DateTime(2026, 10, 26, 12)),
      'Yesterday',
    );
  });

  test('writes call lengths as a clock', () {
    expect(clock(const Duration(seconds: 5)), '0:05');
    expect(clock(const Duration(minutes: 61, seconds: 3)), '1:01:03');
  });

  test('every kind of call has a name and an icon', () {
    for (final kind in CallKind.values) {
      expect(callKindNames[kind], isNotEmpty);
      expect(callKindIcons[kind], isNotNull);
    }
  });

  testWidgets('follows the 12 or 24 hour setting', (tester) async {
    Future<void> show({required bool long}) => tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(alwaysUse24HourFormat: long),
          child: Builder(
            builder: (context) =>
                Text(timeOf(context, DateTime(2026, 1, 1, 17, 5))),
          ),
        ),
      ),
    );
    await show(long: true);
    expect(find.text('17:05'), findsOneWidget);
    await show(long: false);
    expect(find.text('5:05 PM'), findsOneWidget);
  });
}
