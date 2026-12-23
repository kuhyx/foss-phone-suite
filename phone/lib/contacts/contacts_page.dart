import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/access.dart';
import 'package:suite_phone/app/services.dart';
import 'package:suite_phone/contacts/avatar.dart';
import 'package:suite_phone/contacts/blocked_page.dart';
import 'package:suite_phone/contacts/contact.dart';
import 'package:suite_phone/contacts/contact_page.dart';
import 'package:suite_phone/contacts/directory.dart';
import 'package:suite_phone/contacts/edit_page.dart';
import 'package:suite_phone/contacts/empty.dart';
import 'package:suite_phone/contacts/fold.dart';
import 'package:suite_phone/contacts/letter_list.dart';
import 'package:suite_phone/contacts/transfer.dart';

/// The Contacts tab.
class ContactsPage extends StatefulWidget {
  const new({required this.services, super.key});

  final Services services;

  @override
  State<ContactsPage> createState() => _ContactsPageState();
}

class _ContactsPageState extends State<ContactsPage> {
  var _query = '';

  Services get _services => widget.services;

  void _open(Widget page) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

  Widget _row(ContactSummary contact, {bool favourite = false}) => ListTile(
    leading: Avatar(
      android: _services.android,
      name: contact.name,
      photoUri: contact.photoUri,
      version: contact,
    ),
    title: Text(
      contact.name.isEmpty ? '(No name)' : contact.name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
    trailing: favourite
        ? const Icon(Icons.star, semanticLabel: 'Favourite')
        : null,
    onTap: () => _open(ContactPage(services: _services, id: contact.id)),
  );

  Widget _list() {
    final directory = _services.directory;
    if (directory.error != null) {
      return Empty(
        icon: Icons.error_outline,
        title: 'Contacts could not be read',
        message: '${directory.error} Open the app again to retry.',
      );
    }
    if (!directory.loaded) {
      return const Center(child: CircularProgressIndicator());
    }
    final found = directory.contacts
        .where((c) => matchesQuery(c.name, c.numbers, _query))
        .toList();
    if (found.isEmpty) {
      return _query.isEmpty
          ? const Empty(
              icon: Icons.people_outline,
              title: 'No contacts yet',
              message: 'Add one with +, or import a .vcf file from the menu.',
            )
          : const Empty(
              icon: Icons.search_off,
              title: 'Nothing found',
              message: 'Try part of a name or number.',
            );
    }
    // Favourites are listed again on top while not searching.
    final favourites = _query.isEmpty
        ? found.where((c) => c.starred).toList()
        : <ContactSummary>[];
    final rows = [...favourites, ...found];
    return LetterList(
      names: [for (final c in rows) c.name],
      skip: favourites.length,
      itemBuilder: (context, i) =>
          _row(rows[i], favourite: i < favourites.length),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Contacts'),
      actions: [
        PopupMenuButton<String>(
          tooltip: 'More',
          onSelected: (choice) => switch (choice) {
            'import' => unawaited(importContacts(context, _services)),
            'export' => unawaited(exportContacts(context, _services)),
            _ => _open(BlockedPage(services: _services)),
          },
          itemBuilder: (context) => const [
            PopupMenuItem(value: 'import', child: Text('Import .vcf')),
            PopupMenuItem(value: 'export', child: Text('Export all')),
            PopupMenuItem(value: 'blocked', child: Text('Blocked numbers')),
          ],
        ),
      ],
    ),
    floatingActionButton: FloatingActionButton(
      heroTag: null,
      tooltip: 'New contact',
      onPressed: () => _open(EditPage(services: _services)),
      child: const Icon(Icons.person_add),
    ),
    body: PermissionGate(
      android: _services.android,
      permissions: const [readContacts, writeContacts],
      icon: Icons.people_outline,
      title: 'Your contacts',
      reason: 'To show and edit them, Phone needs access to your contacts.',
      onGranted: () => unawaited(_services.directory.reload()),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              0,
              AppSpacing.md,
              AppSpacing.sm,
            ),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search name or number',
              ),
              onChanged: (text) => setState(() => _query = text),
            ),
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: _services.directory,
              builder: (context, _) => _list(),
            ),
          ),
        ],
      ),
    ),
  );
}
