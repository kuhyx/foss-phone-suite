import 'package:flutter_test/flutter_test.dart';
import 'package:suite_phone/contacts/contact_store.dart';
import 'package:suite_phone/contacts/directory.dart';
import 'package:suite_phone/contacts/fold.dart';

import '../support/fake_android.dart';
import '../support/sample.dart';

void main() {
  late FakeAndroid android;
  late ContactDirectory directory;
  late int changes;

  setUp(() {
    android = FakeAndroid()..sampleContacts();
    changes = 0;
    directory = ContactDirectory(android)..addListener(() => changes++);
  });

  test('never asks for the permission and stays unloaded without', () async {
    await directory.reload();
    expect(directory.loaded, isFalse);
    expect(directory.error, isNull);
    expect(android.log, ['hasPermissions']);
  });

  test('finds who a number belongs to, however it is written', () async {
    android.granted.add(readContacts);
    await directory.reload();
    expect(directory.byNumber('+48600100200')?.name, 'Anna Nowak');
    expect(directory.byNumber('700-200-300')?.name, 'Łukasz');
    expect(directory.byNumber('700200301'), isNull);
    expect(directory.byNumber(''), isNull);
    expect(changes, 1);
  });

  test('follows changes made by other apps', () async {
    android.granted.add(readContacts);
    await directory.reload();
    android.tables[contactsUri]!.removeLast();
    android.changeController.add(null);
    await pumpEventQueue();
    expect(directory.contacts.map((c) => c.name), ['Anna Nowak']);
  });

  test('a failed reload keeps the names and clears on the next one', () async {
    android.granted.add(readContacts);
    await directory.reload();
    android.failing.add('query');
    await directory.reload();
    expect(directory.error, 'query failed');
    expect(directory.byNumber('600100200')?.name, 'Anna Nowak');
    android.failing.clear();
    await directory.reload();
    expect(directory.error, isNull);
  });

  test('service numbers match only exactly', () {
    expect(sameNumber('112', '+48 112'), isFalse);
    expect(sameNumber('112', '1 1 2'), isTrue);
    expect(sameNumber('Private', 'Private'), isTrue);
    expect(sameNumber('Private', '112'), isFalse);
  });

  test('names typed with separate accent marks are found', () {
    expect(matchesQuery('Rene\u0301', const [], 'rene'), isTrue);
    expect(matchesQuery('Rene', const [], 'René'), isTrue);
  });
}
