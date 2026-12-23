import 'package:flutter_test/flutter_test.dart';
import 'package:kuhy_clock/src/alarm.dart';
import 'package:kuhy_clock/src/city.dart';
import 'package:kuhy_clock/src/countdown.dart';
import 'package:kuhy_clock/src/stopwatch.dart';
import 'package:timezone/data/latest_10y.dart';

void main() {
  test('says which days an alarm repeats on', () {
    String repeat(int days) => Alarm(hour: 1, minute: 2, days: days).repeat;
    expect(repeat(0), 'Once');
    expect(repeat(0x7f), 'Every day');
    expect(repeat(0x1f), 'Weekdays');
    expect(repeat(0x60), 'Weekends');
    expect(repeat(0x05), 'Mon, Wed');
    expect(const Alarm(hour: 1, minute: 2).time, '01:02');
  });

  test('says how long until something rings', () {
    expect(untilText(const Duration(seconds: 20)), 'less than a minute');
    expect(untilText(const Duration(minutes: 4, seconds: 1)), '5 min');
    expect(untilText(const Duration(hours: 7)), '7 h');
    expect(untilText(const Duration(hours: 7, minutes: 5)), '7 h 5 min');
    expect(untilText(const Duration(days: 1, minutes: 5)), '1 day');
    expect(untilText(const Duration(days: 2, hours: 3)), '2 days 3 h');
  });

  test('a timer reads zero only once it is over', () {
    expect(wholeSeconds(const Duration(milliseconds: 1)), const Duration(seconds: 1));
    expect(wholeSeconds(Duration.zero), Duration.zero);
    expect(lengthText(const Duration(hours: 1, minutes: 30, seconds: 5)), '1 h 30 min 5 s');
    final late = Countdown(
      id: 1,
      length: const Duration(minutes: 1),
      label: '',
      left: Duration.zero,
      endsAt: DateTime(2026),
    );
    expect(late.leftAt(DateTime(2027)), Duration.zero);
  });

  test('works out lap times from the totals', () {
    expect(lapsOf(const [Duration(seconds: 5), Duration(seconds: 7)]), [
      (number: 2, time: const Duration(seconds: 2), total: const Duration(seconds: 7)),
      (number: 1, time: const Duration(seconds: 5), total: const Duration(seconds: 5)),
    ]);
    expect(formatStopwatch(const Duration(minutes: 1, seconds: 2, milliseconds: 345)), '01:02.34');
  });

  test('knows cities, and every one has a time', () {
    initializeTimeZones();
    final all = allCities();
    final winter = DateTime.utc(2026, 12, 23, 12);
    expect(all.length, greaterThan(400));
    expect({for (final city in all) city.stored}, hasLength(all.length));
    City city(String name) => all.singleWhere((city) => city.name == name);
    for (final city in all) {
      expect(city.offsetAt(winter).inHours.abs(), lessThanOrEqualTo(14), reason: city.stored);
    }
    expect(city('Buenos Aires').zone, 'America/Argentina/Buenos_Aires');
    expect(city('Buenos Aires').region, 'America');
    expect(city('Krakow').timeAt(winter).hour, 13);
    expect(city('Krakow').offsetAt(DateTime.utc(2026, 7)), const Duration(hours: 2));
    expect(City.parse(city('Oslo').stored).zone, 'Europe/Berlin');
  });

  test('compares the clock there with the one here', () {
    String text(double there, double here) => differenceText(
      there: Duration(minutes: (there * 60).round()),
      here: Duration(minutes: (here * 60).round()),
      now: DateTime.utc(2026, 12, 31, 20),
    );
    expect(text(1, 1), 'Today, same time');
    expect(text(-5, 1), 'Today, 6 h behind');
    expect(text(9, 1), 'Tomorrow, 8 h ahead');
    expect(text(5.5, 1), 'Tomorrow, 4 h 30 min ahead');
    expect(text(1, 1.5), 'Today, 30 min behind');
    expect(text(-5, 9), 'Yesterday, 14 h behind');
  });
}
