import 'package:flutter/services.dart';
import 'package:suite_phone/app/android.dart';
import 'package:suite_phone/contacts/contact.dart';

const contactsAuthority = 'com.android.contacts';
const _root = 'content://$contactsAuthority';
const contactsUri = '$_root/contacts';
const phonesUri = '$_root/data/phones';
const rawContactsUri = '$_root/raw_contacts';
const dataUri = '$_root/data';
const settingsUri = '$_root/settings';

const nameType = 'vnd.android.cursor.item/name';
const eventType = 'vnd.android.cursor.item/contact_event';
const companyType = 'vnd.android.cursor.item/organization';
const noteType = 'vnd.android.cursor.item/note';
const photoType = 'vnd.android.cursor.item/photo';
const _birthday = 3;

String _text(Object? value) => value?.toString() ?? '';
int _int(Object? value) => int.tryParse(_text(value)) ?? 0;

/// Contacts of every account on the phone, through `ContactsContract`.
///
/// Saving touches only the data rows that changed, so fields this app does not
/// show survive, and a contact is never deleted to be written again.
class ContactStore {
  const new(this._android);

  final Android _android;

  Future<List<ContactSummary>> all() async {
    final numbers = <int, List<String>>{};
    for (final row in await _android.query(
      phonesUri,
      projection: ['contact_id', 'data1'],
    )) {
      numbers
          .putIfAbsent(_int(row['contact_id']), () => [])
          .add(_text(row['data1']));
    }
    final rows = await _android.query(
      contactsUri,
      projection: [
        '_id',
        'lookup',
        'display_name',
        'starred',
        'photo_thumb_uri',
      ],
      sort: 'sort_key COLLATE LOCALIZED',
    );
    return [
      for (final row in rows)
        ContactSummary(
          id: _int(row['_id']),
          lookupKey: _text(row['lookup']),
          name: _text(row['display_name']),
          starred: _int(row['starred']) == 1,
          photoUri: row['photo_thumb_uri'] as String?,
          numbers: numbers[_int(row['_id'])] ?? const [],
        ),
    ];
  }

  /// The contact with its data rows, or null when it is gone.
  Future<Contact?> read(int id) async {
    final found = await _android.query(
      contactsUri,
      projection: [
        '_id',
        'lookup',
        'display_name',
        'starred',
        'name_raw_contact_id',
      ],
      selection: '_id = ?',
      args: ['$id'],
    );
    if (found.isEmpty) return null;
    final readOnlyTypes = await _android.readOnlyAccountTypes();
    final raws = await _android.query(
      rawContactsUri,
      projection: ['_id', 'account_type'],
      selection: 'contact_id = ? AND deleted = 0',
      args: ['$id'],
    );
    final writable = [
      for (final raw in raws)
        if (!readOnlyTypes.contains(raw['account_type'])) _int(raw['_id']),
    ];
    final data = await _android.query(
      dataUri,
      selection: 'contact_id = ?',
      args: ['$id'],
      sort: 'is_super_primary DESC, is_primary DESC, _id',
    );
    bool locked(DbRow row) => !writable.contains(_int(row['raw_contact_id']));
    Iterable<DbRow> of(String mimeType) =>
        data.where((row) => row['mimetype'] == mimeType);
    // The one row of a kind the form edits: a writable, filled one.
    DbRow? single(String mimeType, {bool Function(DbRow)? where}) =>
        of(mimeType)
            .where((row) => !locked(row) && (where?.call(row) ?? true))
            .firstOrNull;
    List<Field> fields(FieldKind kind) => [
      for (final row in of(kind.mimeType))
        if (_text(row['data1']).isNotEmpty)
          Field(
            _text(row['data1']),
            id: _int(row['_id']),
            type: _int(row['data2']),
            label: _text(row['data3']),
            readOnly: locked(row),
          ),
    ];

    // Joined contacts have several names; the form edits the one shown.
    final shown = _int(found.first['name_raw_contact_id']);
    final name =
        single(nameType, where: (r) => _int(r['raw_contact_id']) == shown) ??
        single(nameType);
    final birthday = single(
      eventType,
      where: (row) => _int(row['data2']) == _birthday,
    );
    final company = single(companyType);
    final note = single(noteType, where: (row) => _text(row['data1']) != '');
    final photo = single(photoType, where: (row) => row['data15'] != null);
    final anyPhoto = of(photoType)
        .map((row) => row['data15'])
        .whereType<Uint8List>()
        .firstOrNull;
    return Contact(
      id: id,
      lookupKey: _text(found.first['lookup']),
      rawId: name == null ? writable.firstOrNull : _int(name['raw_contact_id']),
      displayName: _text(found.first['display_name']),
      starred: _int(found.first['starred']) == 1,
      nameId: name == null ? null : _int(name['_id']),
      given: _text(name?['data2']),
      middle: _text(name?['data5']),
      family: _text(name?['data3']),
      phones: fields(FieldKind.phone),
      emails: fields(FieldKind.email),
      addresses: fields(FieldKind.address),
      birthday: _text(birthday?['data1']),
      birthdayId: birthday == null ? null : _int(birthday['_id']),
      company: _text(company?['data1']),
      companyId: company == null ? null : _int(company['_id']),
      note: _text(note?['data1']),
      noteId: note == null ? null : _int(note['_id']),
      photo: anyPhoto == null ? null : await _fullPhoto(id) ?? anyPhoto,
      photoId: photo == null ? null : _int(photo['_id']),
    );
  }

  Future<Uint8List?> _fullPhoto(int id) async {
    try {
      return await _android.readBytes('$contactsUri/$id/display_photo');
    } on Exception {
      return null; // Only the thumbnail exists.
    }
  }

  /// Adds [contact] to [account].
  Future<void> create(Contact contact, Account account) =>
      _android.batch(contactsAuthority, _createOps(contact, account, 0));

  /// Adds every contact it can and returns how many; fails if that is none.
  Future<int> createAll(List<Contact> contacts, Account account) async {
    var added = 0;
    PlatformException? refusal;
    // One transaction per contact keeps each call below Android's size limit.
    for (final contact in contacts) {
      try {
        await create(contact, account);
        added++;
      } on PlatformException catch (e) {
        refusal = e;
      }
    }
    if (added == 0 && refusal != null) throw refusal;
    return added;
  }

  List<Op> _createOps(Contact contact, Account account, int rawIndex) {
    Op data(String mimeType, DbRow values) => Op.insert(
      dataUri,
      {'mimetype': mimeType, ...values},
      backRefs: {'raw_contact_id': rawIndex},
    );
    return [
      Op.insert(rawContactsUri, {
        'account_type': account.type,
        'account_name': account.name,
      }),
      if ([contact.given, contact.middle, contact.family].join().isNotEmpty)
        data(nameType, _nameValues(contact)),
      for (final kind in FieldKind.values)
        for (final field in contact.fields(kind))
          if (field.value.trim().isNotEmpty)
            data(kind.mimeType, {
              'data1': field.value.trim(),
              'data2': field.type,
              if (field.type == 0) 'data3': field.label,
            }),
      if (contact.birthday.isNotEmpty)
        data(eventType, {'data1': contact.birthday, 'data2': _birthday}),
      if (contact.company.isNotEmpty)
        data(companyType, {'data1': contact.company, 'data2': 1}),
      if (contact.note.isNotEmpty) data(noteType, {'data1': contact.note}),
      if (contact.photo != null) data(photoType, {'data15': contact.photo}),
    ];
  }

  DbRow _nameValues(Contact contact) => {
    'data2': contact.given,
    'data5': contact.middle,
    'data3': contact.family,
  };

  /// Writes what differs between [before] (as read) and [after].
  Future<void> update(Contact before, Contact after) async {
    final ops = <Op>[];
    void row(int? id, String mimeType, DbRow values, {required bool empty}) {
      if (id == null) {
        if (!empty) {
          ops.add(
            Op.insert(dataUri, {
              'raw_contact_id': before.rawId,
              'mimetype': mimeType,
              ...values,
            }),
          );
        }
      } else if (empty) {
        ops.add(Op.delete('$dataUri/$id'));
      } else {
        ops.add(Op.update('$dataUri/$id', values));
      }
    }

    String names(Contact c) => [c.given, c.middle, c.family].join('\n');
    if (names(before) != names(after)) {
      final empty = [after.given, after.middle, after.family].join().isEmpty;
      // Kept even when emptied: the row also holds prefixes and phonetics.
      row(
        before.nameId,
        nameType,
        // Otherwise a longer name joined to this contact stays the shown one.
        {..._nameValues(after), if (!empty) 'is_super_primary': 1},
        empty: empty && before.nameId == null,
      );
    }
    for (final kind in FieldKind.values) {
      final kept = {for (final field in after.fields(kind)) field.id: field};
      for (final old in before.fields(kind).where((f) => !f.readOnly)) {
        final now = kept[old.id];
        if (now == null || now.value.trim().isEmpty) {
          ops.add(Op.delete('$dataUri/${old.id}'));
        } else if (now.value != old.value || now.type != old.type) {
          ops.add(
            Op.update('$dataUri/${old.id}', {
              if (now.value != old.value) 'data1': now.value.trim(),
              if (now.type != old.type) ...{'data2': now.type, 'data3': null},
            }),
          );
        }
      }
      for (final field in after.fields(kind).where((f) => f.id == null)) {
        row(null, kind.mimeType, {
          'data1': field.value.trim(),
          'data2': field.type,
        }, empty: field.value.trim().isEmpty);
      }
    }
    if (before.birthday != after.birthday) {
      row(before.birthdayId, eventType, {
        'data1': after.birthday,
        'data2': _birthday,
      }, empty: after.birthday.isEmpty);
    }
    if (before.company != after.company) {
      // Kept even when emptied: the row also holds the job title.
      row(before.companyId, companyType, {
        'data1': after.company,
      }, empty: after.company.isEmpty && before.companyId == null);
    }
    if (before.note != after.note) {
      row(before.noteId, noteType, {
        'data1': after.note,
      }, empty: after.note.isEmpty);
    }
    if (!identical(before.photo, after.photo)) {
      row(before.photoId, photoType, {
        'data15': after.photo,
        'is_super_primary': 1,
      }, empty: after.photo == null);
    }
    if (ops.isNotEmpty) await _android.batch(contactsAuthority, ops);
  }

  Future<void> setStarred(int id, {required bool starred}) =>
      _android.batch(contactsAuthority, [
        Op.update('$contactsUri/$id', {'starred': starred ? 1 : 0}),
      ]);

  Future<void> delete(Contact contact) => _android.batch(contactsAuthority, [
    Op.delete('$contactsUri/lookup/${contact.lookupKey}/${contact.id}'),
  ]);

  /// The accounts new contacts can go to, the phone itself last.
  Future<List<Account>> accounts() async {
    final readOnlyTypes = await _android.readOnlyAccountTypes();
    final found = <Account>{};
    for (final (uri, selection) in const [
      (settingsUri, null),
      (rawContactsUri, 'deleted = 0'),
    ]) {
      for (final row in await _android.query(
        uri,
        projection: ['account_type', 'account_name'],
        selection: selection,
      )) {
        final type = row['account_type'] as String?;
        if (type == null || readOnlyTypes.contains(type)) continue;
        if (type.toLowerCase().contains('sim')) continue;
        found.add(Account(type, row['account_name'] as String?));
      }
    }
    return [...found, const Account()];
  }

  /// Where Android serves a contact as a vCard.
  String vcardUri(String lookupKey) => '$contactsUri/as_vcard/$lookupKey';

  /// The same for many contacts in one file.
  String multiVcardUri(Iterable<String> lookupKeys) =>
      '$contactsUri/as_multi_vcard/${Uri.encodeComponent(lookupKeys.join(':'))}';
}
