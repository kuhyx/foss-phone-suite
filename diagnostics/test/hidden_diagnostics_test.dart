import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _kotlin = 'android/app/src/main/kotlin/com/kuhy/diagnostics/HiddenDiagnostics.kt';

void main() {
  test('on the hidden screen nothing sounds, shakes, shines, records or is saved', () {
    final source = File(_kotlin).readAsStringSync();
    final answered = [
      for (final names in RegExp(r'^ +("\w+"(?:, "\w+")*) ->', multiLine: true).allMatches(source))
        ...names[1]!.replaceAll('"', '').split(', '),
    ];
    expect(answered, [
      'info',
      'battery',
      'radio',
      'samples',
      'vibrationOn',
      'volume',
      'closeCamera',
      'ownEdges',
    ]);
    expect(source, contains('else -> result.error("refused"'));
    for (final name in ['HiddenDiagnostics', 'Phone']) {
      final kotlin = File(_kotlin.replaceFirst('HiddenDiagnostics', name)).readAsStringSync();
      expect(kotlin, isNot(contains('getExternalFilesDir')), reason: 'a records folder saves the run');
    }
  });
}
