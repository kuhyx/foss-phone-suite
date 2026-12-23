import 'package:suite_phone/contacts/fold.dart';

const _keys = ['abc', 'def', 'ghi', 'jkl', 'mno', 'pqrs', 'tuv', 'wxyz'];

String _digit(String char) {
  final key = _keys.indexWhere((letters) => letters.contains(char));
  return key < 0 ? char : '${key + 2}';
}

/// Whether the typed digits spell a name (from the start of any word, running
/// on into the next ones) or appear in one of the numbers.
bool t9Matches(String name, Iterable<String> numbers, String typed) {
  final digits = typed.replaceAll(RegExp('[^0-9]'), '');
  if (digits.isEmpty) return false;
  if (numbers.any((n) => digitsOf(n).contains(digits))) return true;
  final words = [
    for (final word in fold(name).split(RegExp(r'[\s\-.]+')))
      word.split('').map(_digit).join(),
  ];
  return Iterable<int>.generate(words.length)
      .any((start) => words.skip(start).join().startsWith(digits));
}
