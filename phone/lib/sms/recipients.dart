import 'package:suite_phone/contacts/contact.dart';
import 'package:suite_phone/contacts/fold.dart';
import 'package:suite_phone/sms/message.dart';

/// A number to write to, and who has it.
class Recipient {
  new(this.number, {String name = '', this.photoUri})
    : names = [if (name.isNotEmpty) name];

  final String number;

  /// More than one when people share the number, such as at home.
  final List<String> names;
  final String? photoUri;

  String get label => names.isEmpty ? number : names.join(', ');

  bool isNumber(String other) => sameNumber(number, other);
}

/// One entry per number. A [query] that fits a name finds all numbers of that
/// contact, any other only the numbers it fits.
List<Recipient> findRecipients(List<ContactSummary> contacts, String query) {
  final found = <Recipient>[];
  // Comparing each number with all others would make typing slow.
  final byEnding = <String, List<Recipient>>{};
  for (final contact in contacts) {
    final named = matchesQuery(contact.name, const [], query);
    for (final number in contact.numbers.where((n) => canAnswer([n]))) {
      if (!named && !_fits(number, query)) continue;
      final alike = byEnding[_ending(number)] ??= [];
      final known = alike.where((r) => r.isNumber(number)).firstOrNull;
      if (known == null) {
        final recipient = Recipient(
          number,
          name: contact.name,
          photoUri: contact.photoUri,
        );
        alike.add(recipient);
        found.add(recipient);
      } else if (contact.name.isNotEmpty &&
          !known.names.contains(contact.name)) {
        known.names.add(contact.name);
      }
    }
  }
  return found;
}

/// Like [findRecipients], but a [query] that fits nobody finds those with the
/// closest names. A whole number needs nobody close: one can write to it.
List<Recipient> suggestRecipients(List<ContactSummary> contacts, String query) {
  final found = findRecipients(contacts, query);
  if (found.isNotEmpty || typedNumber(query) != null) return found;
  final close = closestTo(
    query,
    contacts.where((c) => c.numbers.any((n) => canAnswer([n]))),
    name: (c) => c.name,
    numbers: (c) => c.numbers,
  );
  return findRecipients(close, '');
}

/// With or without the country prefix, whichever of the two has it.
bool _fits(String number, String query) =>
    matchesQuery('', [number], query) || sameNumber(number, query);

/// Numbers that may be the same one end alike.
String _ending(String number) {
  final digits = digitsOf(number).replaceAll('+', '');
  return digits.length < 7 ? digits : digits.substring(digits.length - 7);
}

/// The number in [text] without spaces and brackets, or null when it is
/// something else.
String? typedNumber(String text) {
  if (!RegExp(r'^[0-9+()\-./\s]+$').hasMatch(text)) return null;
  final number = digitsOf(text.replaceAll(RegExp('[^0-9+]'), ''));
  return canAnswer([number]) ? number : null;
}
