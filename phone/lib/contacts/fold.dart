import 'package:fuzzy_search/fuzzy_search.dart';

/// Lower case without diacritics, so "lodz" finds "Łódź".
String fold(String text) {
  final out = StringBuffer();
  for (final char in text.toLowerCase().split('')) {
    // Combining marks of decomposed names (é typed as e + accent).
    final code = char.codeUnitAt(0);
    if (code >= 0x300 && code <= 0x36f) continue;
    out.write(_plain[char] ?? char);
  }
  return out.toString();
}

final Map<String, String> _plain = {
  for (final entry in _groups.entries)
    for (final char in entry.value.split('')) char: entry.key,
  'ß': 'ss',
  'æ': 'ae',
  'œ': 'oe',
  'þ': 'th',
};

const _groups = {
  'a': 'àáâãäåāăą',
  'c': 'çćĉċč',
  'd': 'ďđð',
  'e': 'èéêëēĕėęě',
  'g': 'ĝğġģ',
  'h': 'ĥħ',
  'i': 'ìíîïĩīĭįı',
  'j': 'ĵ',
  'k': 'ķ',
  'l': 'ĺļľŀł',
  'n': 'ñńņňŉ',
  'o': 'òóôõöøōŏő',
  'r': 'ŕŗř',
  's': 'śŝşšș',
  't': 'ţťŧț',
  'u': 'ùúûüũūŭůűų',
  'w': 'ŵ',
  'y': 'ýÿŷ',
  'z': 'źżž',
};

/// The digits of a number, keeping a leading plus.
String digitsOf(String number) {
  final digits = number.replaceAll(RegExp('[^0-9]'), '');
  return number.trimLeft().startsWith('+') ? '+$digits' : digits;
}

/// Every word of [query] is in the name, or its digits are in a number.
bool matchesQuery(String name, Iterable<String> numbers, String query) {
  final wanted = fold(query.trim());
  if (wanted.isEmpty) return true;
  final folded = fold(name);
  if (wanted.split(RegExp(r'\s+')).every(folded.contains)) return true;
  if (!RegExp(r'^[0-9+()\-. ]+$').hasMatch(wanted)) return false;
  final digits = digitsOf(wanted);
  return digits.isNotEmpty && numbers.any((n) => digitsOf(n).contains(digits));
}

/// The [items] whose names and numbers are the closest to [query]: for when
/// [matchesQuery] fits none, since no search may ever be empty.
List<T> closestTo<T>(
  String query,
  Iterable<T> items, {
  required String Function(T item) name,
  required List<String> Function(T item) numbers,
}) => fuzzyFilter(
  query,
  items,
  (item) => [name(item), ...numbers(item).map(digitsOf)],
);

/// The scroller letter a name is filed under.
String indexLetter(String name) {
  final folded = fold(name.trim());
  if (folded.isEmpty) return '#';
  final first = folded[0].toUpperCase();
  return RegExp(r'^\p{L}$', unicode: true).hasMatch(first) ? first : '#';
}

/// Whether two writings are one number; the country prefix may be missing.
bool sameNumber(String a, String b) {
  final x = digitsOf(a).replaceAll('+', '');
  final y = digitsOf(b).replaceAll('+', '');
  if (x.isEmpty || y.isEmpty) return a == b;
  // Short numbers (service codes) only match exactly.
  if (x.length < 7 || y.length < 7) return x == y;
  final tail = [x.length, y.length, 9].reduce((m, n) => m < n ? m : n);
  return x.substring(x.length - tail) == y.substring(y.length - tail);
}
