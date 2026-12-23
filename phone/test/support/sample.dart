import 'dart:typed_data';

import 'package:suite_phone/calls/call_log_store.dart';
import 'package:suite_phone/contacts/contact.dart';
import 'package:suite_phone/contacts/contact_store.dart';

import 'fake_android.dart';

/// A 1x1 PNG.
final pixel = Uint8List.fromList(const [
  137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, 0, 1, //
  0, 0, 0, 1, 8, 6, 0, 0, 0, 31, 21, 196, 137, 0, 0, 0, 13, 73, 68, 65, 84,
  120, 156, 99, 248, 207, 192, 240, 31, 0, 5, 0, 1, 255, 137, 153, 61, 29, 0,
  0, 0, 0, 73, 69, 78, 68, 174, 66, 96, 130,
]);

extension SampleData on FakeAndroid {
  /// Today a call to 600 and a hidden one; yesterday two from Anna, the last
  /// one missed, and one from a number only the network has a name for.
  void sampleCalls() {
    final now = DateTime.now();
    int at(int daysAgo, int minute) => DateTime(
      now.year,
      now.month,
      now.day - daysAgo,
      0,
      minute,
    ).millisecondsSinceEpoch;
    tables[callsUri] = [
      for (final (id, number, type, date, name) in [
        (5, '600', 2, at(0, 2), null),
        (4, '', 1, at(0, 1), null),
        (3, '600100200', 3, at(1, 3), null),
        (2, '600 100 200', 1, at(1, 2), null),
        (1, '700', 5, at(1, 1), 'Pizza'),
      ])
        {
          '_id': id,
          'number': number,
          'type': type,
          'date': date,
          'duration': 60,
          'name': name,
        },
    ];
  }

  /// Anna (starred, every field, two accounts) and Łukasz.
  void sampleContacts() {
    tables[contactsUri] = [
      {
        '_id': 1,
        'lookup': 'k1',
        'display_name': 'Anna Nowak',
        'starred': 1,
        'photo_thumb_uri': 'content://thumb/1',
      },
      {'_id': 2, 'lookup': 'k2', 'display_name': 'Łukasz', 'starred': 0},
    ];
    tables[phonesUri] = [
      {'contact_id': 1, 'data1': '600 100 200'},
      {'contact_id': 2, 'data1': '+48 700 200 300'},
    ];
    tables[rawContactsUri] = [
      {
        '_id': 10,
        'account_type': 'com.google',
        'account_name': 'me@example.com',
      },
      {'_id': 11, 'account_type': 'com.whatsapp', 'account_name': 'WhatsApp'},
    ];
    tables[settingsUri] = [
      {'account_type': null, 'account_name': null},
      {'account_type': 'vnd.sec.contact.sim', 'account_name': 'SIM'},
    ];
    Map<String, Object?> data(
      int id,
      String mimeType,
      Map<String, Object?> values, {
      int raw = 10,
    }) => {'_id': id, 'raw_contact_id': raw, 'mimetype': mimeType, ...values};
    tables[dataUri] = [
      data(100, nameType, {'data2': 'Anna', 'data3': 'Nowak'}),
      data(101, FieldKind.phone.mimeType, {'data1': '600 100 200', 'data2': 2}),
      data(102, FieldKind.phone.mimeType, {
        'data1': '+48600100200',
        'data2': 2,
      }, raw: 11),
      data(103, FieldKind.email.mimeType, {
        'data1': 'a@example.com',
        'data2': 0,
        'data3': 'Uni',
      }),
      data(104, FieldKind.address.mimeType, {'data1': 'Main 1', 'data2': 1}),
      data(105, eventType, {'data1': '1990-05-31', 'data2': 3}),
      data(106, companyType, {'data1': 'ACME'}),
      data(107, noteType, {'data1': 'Hi'}),
      data(108, photoType, {'data15': pixel}),
    ];
    filter = (uri, selection, args) {
      if (selection == null || !selection.contains('_id = ?')) return null;
      if (uri != contactsUri) return null;
      return [
        for (final row in tables[uri]!)
          if ('${row['_id']}' == args.single) row,
      ];
    };
  }
}
