import 'package:flutter_test/flutter_test.dart';
import 'package:suite_phone/sms/sms_prefs.dart';

import 'support/fake_sms_android.dart';

void main() {
  late FakeSmsAndroid android;
  late SmsPrefs prefs;

  setUp(() {
    android = FakeSmsAndroid();
    prefs = SmsPrefs(android);
  });

  test('starts with sensible settings', () async {
    await prefs.load();
    expect(prefs.answers, defaultAnswers);
    expect(prefs.deliveryReports, isFalse);
    expect(prefs.groupAsSms, isFalse);
    expect(prefs.draft(1), '');
    expect(prefs.sim(1), isNull);
  });

  test('keeps settings for the next start', () async {
    await prefs.setDeliveryReports(on: true);
    await prefs.setGroupAsSms(on: true);
    await prefs.setAnswers(['Later']);
    await prefs.pin(1, on: true);
    await prefs.mute(1, on: true);
    await prefs.setDraft(1, 'hel');
    await prefs.setSim(1, 3);

    final next = SmsPrefs(android);
    await next.load();
    expect(next.deliveryReports, isTrue);
    expect(next.groupAsSms, isTrue);
    expect(next.answers, ['Later']);
    expect(next.isPinned(1), isTrue);
    expect(next.isMuted(1), isTrue);
    expect(next.isMuted(11), isFalse);
    expect(next.draft(1), 'hel');
    expect(next.sim(1), 3);
  });

  test('stores under the names Kotlin reads', () async {
    await prefs.setDeliveryReports(on: true);
    await prefs.setGroupAsSms(on: true);
    await prefs.mute(7, on: true);
    expect(android.stored, {
      'delivery_reports': '1',
      'group_sms': '1',
      'muted.7': '1',
    });
  });

  test('stores nothing for what is back to normal', () async {
    await prefs.setAnswers(['Later']);
    await prefs.setAnswers([...defaultAnswers]);
    await prefs.setDraft(1, 'x');
    await prefs.setDraft(1, '  ');
    await prefs.mute(1, on: true);
    await prefs.mute(1, on: false);
    expect(android.stored, isEmpty);
  });

  test('tells the screens only about real changes', () async {
    var changes = 0;
    prefs.addListener(() => changes++);
    await prefs.setDraft(1, 'x');
    await prefs.setDraft(1, 'x');
    expect(changes, 1);
  });

  test('forgets a deleted conversation and no other', () async {
    await prefs.pin(1, on: true);
    await prefs.setDraft(1, 'x');
    await prefs.pin(11, on: true);
    await prefs.forget(1);
    expect(android.stored, {'pinned.11': '1'});
  });
}
