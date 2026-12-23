import 'package:flutter/foundation.dart';

/// One row of the contacts list.
class ContactSummary {
  const new({
    required this.id,
    required this.lookupKey,
    required this.name,
    this.starred = false,
    this.photoUri,
    this.numbers = const [],
  });

  final int id;
  final String lookupKey;
  final String name;
  final bool starred;
  final String? photoUri;
  final List<String> numbers;
}

/// Where new contacts can be saved; a null [type] is this phone only.
@immutable
class Account {
  const new([this.type, this.name]);

  final String? type;
  final String? name;

  String get label => name ?? 'This phone';

  @override
  bool operator ==(Object other) =>
      other is Account && other.type == type && other.name == name;

  @override
  int get hashCode => Object.hash(type, name);
}

enum FieldKind {
  phone('Phone', 'vnd.android.cursor.item/phone_v2', {
    2: 'Mobile',
    1: 'Home',
    3: 'Work',
    12: 'Main',
    4: 'Work fax',
    5: 'Home fax',
    6: 'Pager',
    7: 'Other',
  }),
  email('Email', 'vnd.android.cursor.item/email_v2', {
    1: 'Home',
    2: 'Work',
    4: 'Mobile',
    3: 'Other',
  }),
  address('Address', 'vnd.android.cursor.item/postal-address_v2', {
    1: 'Home',
    2: 'Work',
    3: 'Other',
  });

  new(this.title, this.mimeType, this.types);

  final String title;
  final String mimeType;

  /// Android's type numbers and their names; 0 means a custom label.
  final Map<int, String> types;
}

/// A phone number, email or address with its label.
class Field {
  const new(
    this.value, {
    required this.type,
    this.id,
    this.label = '',
    this.readOnly = false,
  });

  final int? id;
  final String value;
  final int type;
  final String label;

  /// Synced by an app that does not let others change it.
  final bool readOnly;

  String typeName(FieldKind kind) =>
      type == 0 && label.isNotEmpty ? label : kind.types[type] ?? 'Other';

  Field copyWith({String? value, int? type}) => Field(
    value ?? this.value,
    type: type ?? this.type,
    id: id,
    label: label,
    readOnly: readOnly,
  );
}

/// A contact as far as this app shows it; other data stays in the provider.
class Contact {
  const new({
    this.id,
    this.lookupKey = '',
    this.rawId,
    this.displayName = '',
    this.starred = false,
    this.given = '',
    this.middle = '',
    this.family = '',
    this.nameId,
    this.phones = const [],
    this.emails = const [],
    this.addresses = const [],
    this.birthday = '',
    this.birthdayId,
    this.company = '',
    this.companyId,
    this.note = '',
    this.noteId,
    this.photo,
    this.photoId,
  });

  final int? id;
  final String lookupKey;

  /// The raw contact new data rows are added to.
  final int? rawId;
  final String displayName;
  final bool starred;
  final String given;
  final String middle;
  final String family;
  final int? nameId;
  final List<Field> phones;
  final List<Field> emails;
  final List<Field> addresses;
  final String birthday;
  final int? birthdayId;
  final String company;
  final int? companyId;
  final String note;
  final int? noteId;
  final Uint8List? photo;
  final int? photoId;

  List<Field> fields(FieldKind kind) => switch (kind) {
    FieldKind.phone => phones,
    FieldKind.email => emails,
    FieldKind.address => addresses,
  };

  bool get isEmpty =>
      [
        given,
        middle,
        family,
        company,
        note,
        birthday,
      ].every((text) => text.trim().isEmpty) &&
      FieldKind.values.every(
        (kind) => fields(kind).every((field) => field.value.trim().isEmpty),
      );
}
