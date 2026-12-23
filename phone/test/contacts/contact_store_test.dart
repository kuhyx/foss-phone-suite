import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:suite_phone/app/android.dart';
import 'package:suite_phone/contacts/blocked_store.dart';
import 'package:suite_phone/contacts/contact.dart';
import 'package:suite_phone/contacts/contact_store.dart';

import '../support/fake_android.dart';
import '../support/sample.dart';

void main() {
  late FakeAndroid android;
  late ContactStore store;

  setUp(() {
    android = FakeAndroid()..sampleContacts();
    store = ContactStore(android);
  });

  test('lists contacts with their numbers', () async {
    final all = await store.all();
    expect(all.map((c) => c.name), ['Anna Nowak', 'Łukasz']);
    expect(all.first.numbers, ['600 100 200']);
    expect(all.first.starred, isTrue);
  });

  test('reads a contact, marking rows of read-only accounts', () async {
    android.readOnly = ['com.whatsapp'];
    final contact = (await store.read(1))!;
    expect(contact.given, 'Anna');
    expect(contact.family, 'Nowak');
    expect(contact.phones.map((p) => p.readOnly), [false, true]);
    expect(contact.emails.single.typeName(FieldKind.email), 'Uni');
    expect(contact.addresses.single.typeName(FieldKind.address), 'Home');
    expect(contact.birthday, '1990-05-31');
    expect(contact.company, 'ACME');
    expect(contact.note, 'Hi');
    expect(contact.photo, isNotNull);
    expect(contact.rawId, 10);
    expect(await store.read(99), isNull);
  });

  test('saving an unchanged contact writes nothing', () async {
    final contact = (await store.read(1))!;
    await store.update(contact, contact);
    expect(android.batches, isEmpty);
  });

  test('editing writes only the changed rows, never the contact', () async {
    android.readOnly = ['com.whatsapp'];
    final before = (await store.read(1))!;
    final after = Contact(
      id: 1,
      given: 'Ann',
      family: 'Nowak',
      phones: [
        before.phones.first.copyWith(value: '601'),
        const Field('602', type: 3),
        const Field(' ', type: 2),
      ],
      addresses: [before.addresses.single.copyWith(type: 2)],
      birthdayId: before.birthdayId,
      company: before.company,
      note: 'New',
      photo: Uint8List(1),
    );
    await store.update(before, after);
    final ops = android.ops;
    expect(
      ops.map((op) => '${op.type} ${op.uri.split('/').skip(3).join('/')}'),
      [
        'update data/100', // name
        'update data/101', // changed number
        'insert data', // new number
        'delete data/103', // removed email
        'update data/104', // address label
        'delete data/105', // birthday cleared
        'update data/107', // note
        'update data/108', // photo
      ],
    );
    expect(ops[1].values, {'data1': '601'});
    expect(ops[2].values['raw_contact_id'], 10);
    expect(ops[4].values, {'data2': 2, 'data3': null});
    expect(ops.any((op) => op.uri.contains('raw_contacts')), isFalse);
  });

  test('clearing the name keeps its row; a removed photo is deleted', () async {
    final before = (await store.read(1))!;
    await store.update(
      before,
      Contact(
        phones: before.phones,
        emails: before.emails,
        addresses: before.addresses,
        birthday: before.birthday,
        company: before.company,
        note: before.note,
      ),
    );
    expect(android.ops.map((op) => op.type), ['update', 'delete']);
  });

  test('a new contact goes to the chosen account in one batch', () async {
    await store.create(
      Contact(
        given: 'Jan',
        phones: const [Field('123', type: 0, label: 'Boat')],
        birthday: '--05-31',
        company: 'ACME',
        note: 'n',
        photo: Uint8List(2),
      ),
      const Account('com.google', 'me@example.com'),
    );
    final ops = android.ops;
    expect(ops.first.values, {
      'account_type': 'com.google',
      'account_name': 'me@example.com',
    });
    expect(
      ops.skip(1).every((op) => op.backRefs['raw_contact_id'] == 0),
      isTrue,
    );
    expect(ops.map((op) => op.values['mimetype']).skip(1), [
      nameType,
      FieldKind.phone.mimeType,
      eventType,
      companyType,
      noteType,
      photoType,
    ]);
    expect(ops[2].values['data3'], 'Boat');
    expect(ops.first.toMap()['type'], 'insert');
  });

  test('importing many is one batch per contact', () async {
    await store.createAll(const [
      Contact(given: 'A'),
      Contact(given: 'B'),
    ], const Account());
    expect(android.batches, hasLength(2));
  });

  test('accounts skip read-only and SIM ones, the phone comes last', () async {
    android.readOnly = ['com.whatsapp'];
    expect(await store.accounts(), const [
      Account('com.google', 'me@example.com'),
      Account(),
    ]);
    expect(const Account().label, 'This phone');
    expect(const Account('a', 'b').hashCode, const Account('a', 'b').hashCode);
  });

  test('stars, deletes and names the vCard address', () async {
    await store.setStarred(1, starred: false);
    await store.delete(const Contact(id: 1, lookupKey: 'k1'));
    expect(android.ops.first.values, {'starred': 0});
    expect(android.ops.last.uri, '$contactsUri/lookup/k1/1');
    expect(store.vcardUri('k1'), endsWith('as_vcard/k1'));
    expect(store.multiVcardUri(['a', 'b']), endsWith('as_multi_vcard/a%3Ab'));
  });

  test('a photo without a full size falls back to the thumbnail', () async {
    android.failing.add('readBytes');
    final Android same = android;
    expect((await ContactStore(same).read(1))!.photo, isNotNull);
  });

  test('blocks and unblocks numbers', () async {
    android.tables[blockedUri] = [
      {'_id': 3, 'original_number': '700'},
    ];
    final blocked = BlockedStore(android);
    expect(await blocked.all(), {3: '700'});
    await blocked.block(' 800 ');
    await blocked.unblock(3);
    expect(android.ops.first.values, {'original_number': '800'});
    expect(android.ops.last.uri, '$blockedUri/3');
  });
}
