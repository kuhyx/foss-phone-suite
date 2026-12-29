import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:suite_phone/app/android.dart';
import 'package:suite_phone/contacts/contact.dart';
import 'package:suite_phone/contacts/contact_store.dart';
import 'package:suite_phone/contacts/fold.dart';

const readContacts = 'android.permission.READ_CONTACTS';
const writeContacts = 'android.permission.WRITE_CONTACTS';

/// The contacts list every screen looks names up in, kept current.
class ContactDirectory extends ChangeNotifier {
  new(this._android) {
    _android.changes.listen((_) => reload());
  }

  final Android _android;
  List<ContactSummary> contacts = const [];
  bool loaded = false;
  String? error;

  /// Loads the list if reading contacts is allowed; never asks.
  Future<void> reload() async {
    try {
      if (!await _android.hasPermissions([readContacts])) return;
      contacts = await ContactStore(_android).all();
      error = null;
      loaded = true;
    } on PlatformException catch (e) {
      error = e.message ?? e.code;
    }
    notifyListeners();
  }

  /// Whether [number] is a contact's; null while nobody can tell.
  bool? has(String number) => loaded ? byNumber(number) != null : null;

  ContactSummary? byNumber(String number) => number.isEmpty
      ? null
      : contacts
            .where((c) => c.numbers.any((n) => sameNumber(n, number)))
            .firstOrNull;
}
