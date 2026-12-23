import 'dart:convert';
import 'dart:typed_data';

import 'package:suite_phone/contacts/contact.dart';

/// Reads the contacts of a `.vcf` file, versions 2.1 to 4.0.
List<Contact> parseVcards(Uint8List bytes) {
  // Latin-1 keeps every byte, so each value is decoded with its own charset.
  final lines = _unfold(latin1.decode(bytes));
  final contacts = <Contact>[];
  List<_Line>? card;
  for (final text in lines) {
    final line = _Line.parse(text);
    if (line == null) continue;
    if (line.name == 'BEGIN') {
      card = [];
    } else if (line.name == 'END' && card != null) {
      final contact = _contact(card);
      if (!contact.isEmpty) contacts.add(contact);
      card = null;
    } else {
      card?.add(line);
    }
  }
  return contacts;
}

/// Joins folded lines and quoted-printable continuations.
List<String> _unfold(String text) {
  final lines = <String>[];
  var softBreak = false;
  for (final line in const LineSplitter().convert(text)) {
    if (lines.isNotEmpty && softBreak) {
      lines.last = lines.last.substring(0, lines.last.length - 1) + line;
    } else if (lines.isNotEmpty &&
        (line.startsWith(' ') || line.startsWith('\t'))) {
      lines.last += line.substring(1);
    } else {
      lines.add(line);
    }
    softBreak =
        lines.last.endsWith('=') &&
        lines.last.toUpperCase().contains('QUOTED-PRINTABLE');
  }
  return lines;
}

class _Line {
  const new(this.name, this.params, this.raw);

  static _Line? parse(String text) {
    final colon = text.indexOf(':');
    if (colon < 0) return null;
    final head = text.substring(0, colon).split(';');
    return _Line(head.first.split('.').last.toUpperCase(), [
      for (final p in head.skip(1)) p.toUpperCase(),
    ], text.substring(colon + 1));
  }

  final String name;
  final List<String> params;
  final String raw;

  /// The kinds named by `TYPE=a,b` or, in 2.1, by bare parameters.
  Set<String> get types => {
    for (final p in params)
      if (p.startsWith('TYPE='))
        ...p.substring(5).replaceAll('"', '').split(',')
      else if (!p.contains('='))
        p,
  };

  /// The parts between `;`, decoded.
  List<String> get parts {
    final quoted = params.any((p) => p.endsWith('QUOTED-PRINTABLE'));
    final latin = params.any((p) => p == 'CHARSET=ISO-8859-1');
    return [
      for (final part in raw.split(RegExp(r'(?<!\\);')))
        _decode(part, quoted: quoted, latin: latin),
    ];
  }

  String get value => parts.join(';').trim();

  static String _decode(
    String part, {
    required bool quoted,
    required bool latin,
  }) {
    var text = part;
    if (quoted) {
      text = text
          .replaceAllMapped(
            RegExp('=([0-9A-Fa-f]{2})'),
            (m) => String.fromCharCode(int.parse(m[1]!, radix: 16)),
          )
          .replaceAll('\r\n', '\n');
    }
    if (!latin) {
      text = utf8.decode(latin1.encode(text), allowMalformed: true);
    }
    return text.replaceAllMapped(
      RegExp(r'\\(.)'),
      (m) => m[1] == 'n' || m[1] == 'N' ? '\n' : m[1]!,
    );
  }
}

Contact _contact(List<_Line> lines) {
  _Line? first(String name) => lines.where((l) => l.name == name).firstOrNull;
  String at(List<String> parts, int i) => i < parts.length ? parts[i] : '';

  var family = '';
  var given = '';
  var middle = '';
  final structured = first('N')?.parts ?? const [];
  family = at(structured, 0).trim();
  given = at(structured, 1).trim();
  middle = at(structured, 2).trim();
  if ('$family$given$middle'.isEmpty) given = first('FN')?.value ?? '';

  List<Field> fields(String name, int Function(Set<String>) type) => [
    for (final line in lines.where((l) => l.name == name))
      if (line.value.isNotEmpty)
        Field(
          name == 'ADR'
              ? line.parts.where((p) => p.trim().isNotEmpty).join('\n')
              : line.value.replaceFirst('tel:', ''),
          type: type(line.types),
        ),
  ];
  int place(Set<String> types) => types.contains('HOME')
      ? 1
      : types.contains('WORK')
      ? 2
      : 3;

  final birthday = first('BDAY')?.value.split('T').first ?? '';
  final compact = RegExp(r'^(\d{4}|--)(\d{2})(\d{2})$').firstMatch(birthday);
  return Contact(
    family: family,
    given: given,
    middle: middle,
    phones: fields(
      'TEL',
      (t) => t.contains('CELL')
          ? 2
          : t.contains('FAX')
          ? (t.contains('HOME') ? 5 : 4)
          : t.contains('HOME')
          ? 1
          : t.contains('WORK')
          ? 3
          : 7,
    ),
    emails: fields('EMAIL', place),
    addresses: fields('ADR', place),
    birthday: compact == null
        ? birthday
        : '${compact[1]}${compact[1] == '--' ? '' : '-'}'
              '${compact[2]}-${compact[3]}',
    company: (first('ORG')?.parts ?? const [])
        .where((p) => p.trim().isNotEmpty)
        .join(', '),
    note: first('NOTE')?.value ?? '',
    photo: _photo(first('PHOTO')),
  );
}

Uint8List? _photo(_Line? line) {
  if (line == null) return null;
  var data = line.raw;
  final inline = data.indexOf('base64,');
  if (inline >= 0) {
    data = data.substring(inline + 7);
  } else if (!line.params.any(
    (p) => p == 'ENCODING=BASE64' || p == 'ENCODING=B' || p == 'BASE64',
  )) {
    return null; // A link: this app has no network.
  }
  try {
    return base64.decode(data.replaceAll(RegExp(r'\s'), ''));
  } on FormatException {
    return null;
  }
}
