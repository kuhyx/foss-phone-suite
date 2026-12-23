import 'package:suite_phone/contacts/contact.dart';
import 'package:suite_phone/contacts/directory.dart';
import 'package:suite_phone/contacts/fold.dart';

/// Names for numbers, quick enough for a list of a thousand conversations.
class People {
  new(this._directory) {
    _directory.addListener(() => _index = null);
  }

  final ContactDirectory _directory;
  Map<String, List<(String, ContactSummary)>>? _index;

  /// Numbers that may be the same one share their last digits.
  static String _key(String number) {
    final digits = digitsOf(number).replaceAll('+', '');
    if (digits.isEmpty) return number;
    return digits.length < 7 ? digits : digits.substring(digits.length - 7);
  }

  ContactSummary? contactOf(String number) {
    if (_index == null) {
      final index = _index = {};
      for (final contact in _directory.contacts) {
        for (final own in contact.numbers) {
          (index[_key(own)] ??= []).add((own, contact));
        }
      }
    }
    return _index![_key(number)]
        ?.where((entry) => sameNumber(entry.$1, number))
        .firstOrNull
        ?.$2;
  }

  String nameOf(String number) {
    if (number.isEmpty) return 'Unknown sender';
    final name = contactOf(number)?.name ?? '';
    return name.isEmpty ? number : name;
  }

  /// "Anna Nowak" or "Anna Nowak, 600100200".
  String titleOf(List<String> numbers) =>
      numbers.isEmpty ? nameOf('') : numbers.map(nameOf).join(', ');
}
