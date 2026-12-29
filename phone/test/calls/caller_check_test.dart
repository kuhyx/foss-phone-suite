import 'package:flutter_test/flutter_test.dart';
import 'package:suite_phone/app/services.dart';
import 'package:suite_phone/calls/call_log_page.dart';
import 'package:suite_phone/calls/caller_check.dart';
import 'package:suite_phone/calls/ratings.dart';
import 'package:suite_phone/contacts/directory.dart';

import '../support/fake_android.dart';
import '../support/rating_page.dart';
import '../support/sample.dart';

const _stranger = '+48158000100';

void main() {
  late FakeAndroid android;
  late Services services;

  setUp(() async {
    android = FakeAndroid()
      ..granted.addAll([readCallLog, readContacts])
      ..pages['${ratingSite}158000100'] = ratingPage(bad: 10);
    services = Services(android);
    await services.ratings.want(on: true);
  });

  Future<String?> warning(String number) async {
    await checkCaller(services, number);
    // Kotlin waits for exactly this.
    expect(android.warnings.keys, [number]);
    return android.warnings[number];
  }

  test('warns of a stranger who calls for the first time', () async {
    expect(
      await warning(_stranger),
      'Suspected spam · 10 of 10 ratings on odebractelefon.pl are bad, '
      'mostly "Telemarketer".',
    );
  });

  test('says what the phone knows itself without asking others', () async {
    await services.spam.mark(_stranger, spam: true);
    expect(await warning(_stranger), 'Spam · You reported this number.');
    expect(android.log.join(), isNot(contains('fetch')));
  });

  test('says nothing of a contact or without a yes', () async {
    android.sampleContacts();
    expect(await warning('600100200'), isNull);
    android.warnings.clear();
    await services.ratings.want(on: false);
    expect(await warning(_stranger), isNull);
    expect(android.log.join(), isNot(contains('fetch')));
  });

  test('answers also when the call log cannot be read', () async {
    android.failing.add('query');
    expect(await warning(_stranger), isNull);
  });
}
