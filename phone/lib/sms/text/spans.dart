/// What a tap on a piece of a message does.
enum SpanKind {
  /// Nothing.
  text,

  /// Opens the target, a web or mail address.
  link,

  /// Offers to call or write to the target, a phone number.
  phone,
}

final _found = RegExp(
  r'(?<mail>[\w.+-]+@[\w-]+(?:\.[\w-]+)+)'
  r'|(?<link>(?:https?://|www\.)[^\s<>"]+'
  // Without http only common endings: "Koniec.To" is a missing space.
  r'|(?<![\w.-])[a-z0-9-]+(?:\.[a-z0-9-]+)*'
  r'\.(?:pl|com|net|org|eu|io|gov|info|app|dev|uk|de|cz|sk|ly|gl)'
  r'(?![\w-]|\.\w)(?:/[^\s<>"]*)?)'
  // The longest run of digits and separators; [_phone] judges it as a whole.
  r'|(?<number>(?<![\p{L}\d_+])\+?\(?\d+(?:(?:\) ?| \(|[-.,/: ])\d+)*'
  r'(?![\p{L}\d_]))',
  caseSensitive: false,
  unicode: true,
);

/// [text] cut into plain pieces, links and phone numbers. Joined, the pieces
/// are the text again.
List<({String text, SpanKind kind, String target})> spansOf(String text) {
  final spans = <({String text, SpanKind kind, String target})>[];
  var end = 0;
  for (final match in _found.allMatches(text)) {
    final (piece, kind, target) = _judge(match);
    if (kind == SpanKind.text) continue;
    if (match.start > end) {
      spans.add((
        text: text.substring(end, match.start),
        kind: SpanKind.text,
        target: '',
      ));
    }
    spans.add((text: piece, kind: kind, target: target));
    end = match.start + piece.length;
  }
  if (end < text.length) {
    spans.add((text: text.substring(end), kind: SpanKind.text, target: ''));
  }
  return spans;
}

(String, SpanKind, String) _judge(RegExpMatch match) {
  final mail = match.namedGroup('mail');
  if (mail != null) return (mail, SpanKind.link, 'mailto:$mail');
  final number = match.namedGroup('number');
  if (number != null) {
    final phone = _phone(number);
    return (
      number,
      phone == null ? SpanKind.text : SpanKind.phone,
      phone ?? '',
    );
  }
  final link = _trim(match.namedGroup('link')!);
  final complete = link.toLowerCase().startsWith('http');
  return (link, SpanKind.link, complete ? link : 'https://$link');
}

/// Drops the full stop or bracket of the sentence around a link.
String _trim(String link) {
  var end = link.length;
  while (end > 0) {
    final last = link[end - 1];
    final open = link.substring(0, end).split('(').length;
    final closed = link.substring(0, end).split(')').length;
    if (!'.,;:!?\'"'.contains(last) && !(last == ')' && closed > open)) break;
    end--;
  }
  return link.substring(0, end);
}

final _date = RegExp(r'^(?:\d{4}-\d\d?-\d\d?|\d\d?-\d\d?-\d{4})$');

/// The number to call, or null for a date, an amount, an account or a parcel.
String? _phone(String run) {
  if (run.contains(RegExp('[.,/:]')) || _date.hasMatch(run)) return null;
  final digits = run.replaceAll(RegExp(r'\D'), '');
  final abroad = run.startsWith('+') || digits.startsWith('00');
  if (digits.length < 7 || digits.length > (abroad ? 15 : 11)) return null;
  return run.startsWith('+') ? '+$digits' : digits;
}

/// The words that announce a one-time code. The notification in Kotlin uses
/// these three patterns too, because it must work without Dart: keep them the
/// same, and usable by both (ignoring case is a flag on both sides).
const codeWord =
    r'(?<![\p{L}\d])(?:kod(?:u|em|y)?|has[łl][oa]|(?:pass)?codes?|password|otp|pin)'
    r'(?![\p{L}\d])';

/// The code itself, in its only group. Not a part of a date, an amount, a
/// phone number or an account number.
const codeNumber = '$_codeDigits$_codeEnd';
const _codeDigits =
    r'(?<![\p{L}\d.+*-])(?<!\d[.,:/ -])(?:G-)?(\d{3}[ -]\d{3}|\d{4,8})';
const _codeEnd = r'(?![\p{L}\d]|[.,:/ -]\d| ?(?:pln|zł|zl|eur|usd|gbp|€|\$))';

final _codeAfter = RegExp(
  '$codeWord[\\s\\S]{0,60}?$codeNumber',
  caseSensitive: false,
  unicode: true,
);
final _codeBefore = RegExp(
  '$codeNumber\\D{0,60}?$codeWord',
  caseSensitive: false,
  unicode: true,
);

/// The one-time code in a message, digits only, or null.
String? codeIn(String text) =>
    (_codeAfter.firstMatch(text) ?? _codeBefore.firstMatch(text))
        ?.group(1)!
        .replaceAll(RegExp(r'\D'), '');
