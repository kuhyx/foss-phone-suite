import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:suite_phone/contacts/contact.dart';
import 'package:suite_phone/contacts/vcard.dart';

void main() {
  List<Contact> parse(String text) => parseVcards(utf8.encode(text));

  test('reads what Android itself exports (2.1, quoted-printable)', () {
    final contacts = parse(
      'BEGIN:VCARD\r\n'
      'VERSION:2.1\r\n'
      'N;CHARSET=UTF-8;ENCODING=QUOTED-PRINTABLE:=C5=81=C3=B3d=C5=BA;=\r\n'
      '=C5=BBaneta;;;\r\n'
      'TEL;CELL:600-100-200\r\n'
      'TEL;HOME;FAX:1\r\n'
      'TEL;WORK;FAX:2\r\n'
      'TEL;HOME:3\r\n'
      'TEL;WORK:4\r\n'
      'TEL:5\r\n'
      'EMAIL;HOME:a@example.com\r\n'
      'ADR;WORK:;;Main 1;Town;;00-001;Poland\r\n'
      'BDAY:19900531\r\n'
      'ORG:ACME;Sales\r\n'
      'NOTE:line one\\nline two\\; more\r\n'
      'PHOTO;ENCODING=BASE64;JPEG:AAEC\r\n'
      ' Aw==\r\n'
      '\r\n'
      'END:VCARD\r\n',
    );
    final c = contacts.single;
    expect(c.family, 'Łódź');
    expect(c.given, 'Żaneta');
    expect(c.phones.map((p) => p.type), [2, 5, 4, 1, 3, 7]);
    expect(c.emails.single.type, 1);
    expect(c.addresses.single.value, 'Main 1\nTown\n00-001\nPoland');
    expect(c.addresses.single.type, 2);
    expect(c.birthday, '1990-05-31');
    expect(c.company, 'ACME, Sales');
    expect(c.note, 'line one\nline two; more');
    expect(c.photo, [0, 1, 2, 3]);
  });

  test('reads 3.0 and 4.0 forms', () {
    final contacts = parse(
      'BEGIN:VCARD\n'
      'VERSION:4.0\n'
      'FN:Only Name\n'
      'item1.TEL;TYPE="cell,voice":tel:+48600\n'
      'EMAIL;TYPE=other:b@example.com\n'
      'BDAY:--0531\n'
      'PHOTO:data:image/png;base64,AAEC\n'
      'END:VCARD\n'
      'BEGIN:VCARD\n'
      'N;CHARSET=ISO-8859-1:Müller;;;;\n'
      'PHOTO;VALUE=uri:https://example.com/a.jpg\n'
      'END:VCARD\n'
      'BEGIN:VCARD\n'
      'N:Bad;Photo;;;\n'
      'PHOTO;ENCODING=b:***\n'
      'END:VCARD\n'
      'BEGIN:VCARD\n'
      'END:VCARD\n'
      'rubbish\n',
    );
    expect(contacts, hasLength(3));
    expect(contacts[0].given, 'Only Name');
    expect(contacts[0].phones.single.value, '+48600');
    expect(contacts[0].phones.single.type, 2);
    expect(contacts[0].emails.single.type, 3);
    expect(contacts[0].birthday, '--05-31');
    expect(contacts[0].photo, [0, 1, 2]);
    expect(contacts[1].photo, isNull);
    expect(contacts[2].photo, isNull);
  });

  test('reads line breaks of a quoted-printable note as plain ones', () {
    final contact = parse(
      'BEGIN:VCARD\r\n'
      'VERSION:2.1\r\n'
      'N:Doe;Jan;;;\r\n'
      'NOTE;CHARSET=UTF-8;ENCODING=QUOTED-PRINTABLE:gate 12=0D=0Aring =\r\n'
      'twice=0D=0A=C5=81\r\n'
      'END:VCARD\r\n',
    ).single;
    expect(contact.note, 'gate 12\nring twice\nŁ');
  });
}
