import 'package:flutter_test/flutter_test.dart';
import 'package:suite_camera/app/format.dart';

void main() {
  test('lengths read like a clock', () {
    expect(clock(Duration.zero), '0:00');
    expect(clock(const Duration(minutes: 1, seconds: 5)), '1:05');
    expect(clock(const Duration(hours: 1, minutes: 2, seconds: 5)), '1:02:05');
  });

  test('dates and sizes are short', () {
    expect(day(DateTime(2026, 1, 2, 3, 4)), '2026-01-02 03:04');
    expect(megabytes(2540000), '2.5 MB');
  });
}
