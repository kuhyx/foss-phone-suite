import 'package:flutter_test/flutter_test.dart';
import 'package:suite_phone/app/android.dart';
import 'package:suite_phone/contacts/contact.dart';
import 'package:suite_phone/contacts/contact_store.dart';

import '../support/fake_android.dart';
import '../support/sample.dart';

/// [contact] with some fields typed over, as the edit page hands it back.
Contact typed(
  Contact contact, {
  String? given,
  String? family,
  String? company,
  List<Field>? phones,
  List<Field>? emails,
}) => Contact(
  id: contact.id,
  lookupKey: contact.lookupKey,
  rawId: contact.rawId,
  given: given ?? contact.given,
  middle: contact.middle,
  family: family ?? contact.family,
  phones: phones ?? contact.phones,
  emails: emails ?? contact.emails,
  addresses: contact.addresses,
  birthday: contact.birthday,
  company: company ?? contact.company,
  note: contact.note,
  photo: contact.photo,
);

void main() {
  late FakeAndroid android;
  late ContactStore store;

  setUp(() {
    android = FakeAndroid()..sampleContacts();
    store = ContactStore(android);
  });

  /// Saves what [edit] returns and gives back the writes.
  Future<List<Op>> save(Contact Function(Contact) edit) async {
    final before = (await store.read(1))!;
    await store.update(before, edit(before));
    return android.ops;
  }

  test('a new name becomes the name shown for the contact', () async {
    final op = (await save((c) => typed(c, given: 'Ann'))).single;
    expect(op.values['data2'], 'Ann');
    // Android builds the full name (data1) from the parts, unless it is given.
    expect(op.values, isNot(contains('data1')));
    // Joined contacts show the longest name, except when one is marked.
    expect(op.values['is_super_primary'], 1);
  });

  test('a name typed for a nameless contact is shown too', () async {
    android.tables[dataUri]!.removeWhere((row) => row['mimetype'] == nameType);
    final op = (await save((c) => typed(c, given: 'Ann'))).single;
    expect(op.type, 'insert');
    expect(op.values['raw_contact_id'], 10);
    expect(op.values['is_super_primary'], 1);
  });

  test('the form edits the name that the list shows', () async {
    android.tables[contactsUri]!.first['name_raw_contact_id'] = 11;
    android.tables[dataUri]!.add({
      '_id': 109,
      'raw_contact_id': 11,
      'mimetype': nameType,
      'data2': 'Anna Maria',
      'data3': 'Nowak',
    });
    expect((await store.read(1))!.given, 'Anna Maria');
    final op = (await save((c) => typed(c, given: 'Ann'))).single;
    expect(op.uri, '$dataUri/109');
  });

  test('a cleared company keeps the job title stored with it', () async {
    final op = (await save((c) => typed(c, company: ''))).single;
    expect(op.type, 'update');
    expect(op.uri, '$dataUri/106');
    expect(op.values, {'data1': ''});
  });

  test('a new number leaves its custom label alone', () async {
    final op = (await save(
      (c) => typed(c, emails: [c.emails.single.copyWith(value: ' b@x.pl ')]),
    )).single;
    expect(op.uri, '$dataUri/103');
    expect(op.values, {'data1': 'b@x.pl'});
  });

  test('rows of other apps are never written', () async {
    android.readOnly = ['com.whatsapp'];
    final ops = await save((c) => typed(c, phones: const []));
    expect(ops.map((op) => '${op.type} ${op.uri}'), ['delete $dataUri/101']);
  });

  test('a contact owned by another app has nothing to edit', () async {
    android.readOnly = ['com.whatsapp', 'com.google'];
    final contact = (await store.read(1))!;
    expect(contact.rawId, isNull);
    expect(contact.displayName, 'Anna Nowak');
    expect(contact.phones.every((phone) => phone.readOnly), isTrue);
  });

  test('the full size photo is shown when there is one', () async {
    android.files['$contactsUri/1/display_photo'] = pixel;
    expect((await store.read(1))!.photo, same(pixel));
  });
}
