import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/access.dart';
import 'package:suite_phone/app/attempt.dart';
import 'package:suite_phone/app/services.dart';
import 'package:suite_phone/contacts/contact.dart';
import 'package:suite_phone/contacts/directory.dart';
import 'package:suite_phone/contacts/vcard.dart';

const _reason = 'To do this, Phone needs access to your contacts.';

/// Asks where new contacts go; null when the user backs out.
Future<Account?> chooseAccount(
  BuildContext context,
  List<Account> accounts,
) async {
  if (accounts.length == 1) return accounts.single;
  return await showDialog<Account>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Save to'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final account in accounts)
            ListTile(
              title: Text(account.label),
              onTap: () => Navigator.pop(context, account),
            ),
        ],
      ),
    ),
  );
}

/// Adds the contacts of a `.vcf` file, picked or handed over in [uri].
Future<void> importContacts(
  BuildContext context,
  Services services, {
  String? uri,
}) async {
  final android = services.android;
  if (!await ensurePermissions(context, android, [
    readContacts,
    writeContacts,
  ], _reason)) {
    return;
  }
  if (!context.mounted) return;
  await attempt(context, 'import the file', () async {
    final bytes = uri == null
        ? await android.openDocument([
            'text/x-vcard',
            'text/vcard',
            'text/directory',
          ])
        : await android.readBytes(uri);
    if (!context.mounted) return;
    if (bytes == null) {
      if (uri != null) {
        showError(context, 'That file is no longer there. Open it again.');
      }
      return;
    }
    final found = parseVcards(bytes);
    if (found.isEmpty) {
      showError(context, 'No contacts in that file. Pick a .vcf file.');
      return;
    }
    final accounts = await services.contacts.accounts();
    if (!context.mounted) return;
    final account = await chooseAccount(context, accounts);
    if (account == null) return;
    final added = await services.contacts.createAll(found, account);
    await services.directory.reload();
    if (!context.mounted) return;
    if (added == found.length) {
      showToast(context, 'Imported $added contact(s).');
    } else {
      showError(
        context,
        'Added $added of ${found.length} contacts, Android refused the rest. '
        'Importing again would add the same ones twice.',
      );
    }
  });
}

/// Writes every contact into one `.vcf` file of the user's choosing.
Future<void> exportContacts(BuildContext context, Services services) async {
  if (!await ensurePermissions(context, services.android, [
    readContacts,
  ], _reason)) {
    return;
  }
  if (!context.mounted) return;
  await attempt(context, 'export the contacts', () async {
    final contacts = await services.contacts.all();
    if (!context.mounted) return;
    if (contacts.isEmpty) {
      showToast(context, 'There are no contacts to export.');
      return;
    }
    final bytes = await services.android.readBytes(
      services.contacts.multiVcardUri(contacts.map((c) => c.lookupKey)),
    );
    if (bytes == null) {
      if (context.mounted) {
        showError(context, 'Android gave no contacts file. Try again.');
      }
      return;
    }
    final saved = await services.android.saveDocument(
      'contacts.vcf',
      'text/x-vcard',
      bytes,
    );
    if (saved && context.mounted) showToast(context, 'Contacts exported.');
  });
}
