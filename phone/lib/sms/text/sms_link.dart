final _link = RegExp(
  r'^(?:sms|mms)(?:to)?:(?://)?([^?&]*)(?:[?&](.*))?$',
  caseSensitive: false,
  dotAll: true,
);

/// The recipients and text of an sms:, smsto:, mms: or mmsto: link, or null
/// for any other link. A plus stays a plus (RFC 5724), also in the text.
({List<String> numbers, String body})? parseSmsLink(String link) {
  final match = _link.firstMatch(link.trim());
  if (match == null) return null;
  final fields = (match.group(2) ?? '').split('&');
  final body = fields.where((f) => f.toLowerCase().startsWith('body='));
  return (
    numbers: [
      for (final number in _decode(match.group(1)!).split(RegExp('[,;]')))
        if (number.trim().isNotEmpty) number.trim(),
    ],
    body: body.isEmpty ? '' : _decode(body.first.substring(5)),
  );
}

String _decode(String text) {
  try {
    return Uri.decodeComponent(text);
    // Thrown for a lone "%"; the text is still worth showing.
    // ignore: avoid_catching_errors
  } on ArgumentError {
    return text;
  }
}
