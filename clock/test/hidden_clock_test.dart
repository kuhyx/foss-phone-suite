import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _kotlin = 'android/app/src/main/kotlin/com/kuhy/clock/HiddenClock.kt';

void main() {
  test('the hidden screen, which shows the real alarms, can only read', () {
    final source = File(_kotlin).readAsStringSync();
    final answered = RegExp(r'"(\w+)" ->').allMatches(source).map((name) => name[1]);
    expect(answered, ['canCoverLockScreen']);
    expect(source, contains('else -> throw Refused()'));
  });
}
