import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _kotlin = 'android/app/src/main/kotlin/com/kuhy/phone/HiddenPhone.kt';

void main() {
  test('the hidden screen, which shows the real phone, can only read', () {
    final source = File(_kotlin).readAsStringSync();
    final answered = {
      for (final line in RegExp(
        r'^\s+((?:"\w+"(?:, )?)+) ->',
        multiLine: true,
      ).allMatches(source))
        ...RegExp(r'\w+').allMatches(line[1]!).map((name) => name[0]!),
    };
    expect(answered, {
      'hasPermissions',
      'isDefaultDialer',
      'getFlag',
      'getList',
      'sims',
      'isEmergency',
      'calls',
      'initialLaunch',
      'query',
      'readBytes',
      'readOnlyAccountTypes',
      'isDefault',
      'maxMmsSize',
      'fileInfo',
      'jpeg',
      'prefs',
      'setOpenThread',
      'isPaired',
    });
    expect('else -> throw Refused()'.allMatches(source), hasLength(3));
  });
}
