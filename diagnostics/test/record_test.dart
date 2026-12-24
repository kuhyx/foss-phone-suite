import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuhy_diagnostics/src/check.dart';
import 'package:kuhy_diagnostics/src/device.dart';
import 'package:kuhy_diagnostics/src/record.dart';

import 'fake_phone.dart';

List<String> names(String folder) =>
    [for (final file in Directory(folder).listSync()) file.uri.pathSegments.last]..sort();

void main() {
  useFakePhone();

  testWidgets('a run leaves what it found, why, and what was measured', (tester) async {
    phone.broken['radio'] = PlatformException(code: 'failed', message: 'The antenna is gone');
    phone.vibrationOn = false;
    await open(tester);
    await tap(tester, 'Include tests that need your help');
    await tap(tester, 'Start 13 tests');

    final file = Directory(phone.records!).listSync().single as File;
    final record = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
    expect(record, containsPair('app', '0.0.8'));
    expect(record, containsPair('phone', 'Google Pixel 6a'));
    expect(DateTime.parse(record['at']! as String).isUtc, isTrue);
    final checks = {
      for (final check in (record['checks']! as List).cast<Map<String, Object?>>()) check['check']: check,
    };
    expect(checks, hasLength(13));
    expect(
      checks['battery'],
      containsPair('measured', {
        'battery': [phone.battery],
      }),
    );
    expect(checks['wifi'], {
      'check': 'wifi',
      'title': 'Wi-Fi',
      'outcome': 'failed',
      'why': 'The antenna is gone',
    });
    // Android would drop the vibration without a word; that is no broken motor.
    expect(checks['vibration'], containsPair('outcome', 'untested'));
    expect(checks['vibration'], containsPair('why', startsWith("Vibration is off in the phone's settings.")));
    expect(phone.named('vibrate'), isEmpty);
  });

  test('keeps the newest records', () {
    final info = PhoneInfo(name: '', android: '', patch: '', cache: '', records: phone.records);
    const finding = (check: Check.nfc, result: Result.passed(), measured: <String, List<Object?>>{});
    for (var i = 0; i < keptRecords + 2; i++) {
      writeRecord(info, DateTime.utc(2026).add(Duration(minutes: i)), [finding]);
    }
    expect(names(phone.records!), hasLength(keptRecords));
    expect(names(phone.records!).first, '2026-01-01T00-02-00.000Z.json');
  });

  test('a sensor that answers nonsense is on record as such', () {
    writeRecord(
      PhoneInfo(name: '', android: '', patch: '', cache: '', records: phone.records),
      DateTime.utc(2026),
      [
        (
          check: Check.gyroscope,
          result: const Result.failed('Nonsense'),
          measured: {
            'gyroscope': [
              [double.nan, double.infinity, 1.5],
            ],
          },
        ),
      ],
    );
    final file = Directory(phone.records!).listSync().single as File;
    expect(file.readAsStringSync(), contains('["NaN","Infinity",1.5]'));
  });

  test('a run goes on without storage for the record', () {
    const finding = (check: Check.nfc, result: Result.passed(), measured: <String, List<Object?>>{});
    File(phone.records!).writeAsStringSync('in the way');
    for (final folder in [phone.records, null]) {
      writeRecord(
        PhoneInfo(name: '', android: '', patch: '', cache: '', records: folder),
        DateTime.utc(2026),
        [finding],
      );
    }
    expect(File(phone.records!).readAsStringSync(), 'in the way');
  });
}
