import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/attempt.dart';
import 'package:suite_phone/app/services.dart';
import 'package:suite_phone/calls/dialer.dart';
import 'package:suite_phone/contacts/block.dart';
import 'package:suite_phone/contacts/contact.dart';
import 'package:suite_phone/contacts/edit_page.dart';
import 'package:suite_phone/contacts/empty.dart';
import 'package:suite_phone/contacts/fold.dart';

class ContactPage extends StatefulWidget {
  const new({required this.services, required this.id, super.key});

  final Services services;
  final int id;

  @override
  State<ContactPage> createState() => _ContactPageState();
}

class _ContactPageState extends State<ContactPage> {
  Contact? _contact;
  var _loading = true;
  String? _error;

  Services get _services => widget.services;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    Contact? contact;
    String? error;
    try {
      contact = await _services.contacts.read(widget.id);
    } on PlatformException catch (e) {
      error = e.message ?? e.code;
    }
    if (mounted) {
      setState(() {
        _contact = contact;
        _error = error;
        _loading = false;
      });
    }
  }

  Future<void> _star(Contact contact) async {
    if (!await attempt(
      context,
      'change the favourite',
      () =>
          _services.contacts.setStarred(contact.id!, starred: !contact.starred),
    )) {
      return;
    }
    await _load();
    await _services.directory.reload();
  }

  Future<void> _edit(Contact contact) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => EditPage(services: _services, contact: contact),
      ),
    );
    await _load();
  }

  Future<void> _delete(Contact contact) async {
    final name = contact.displayName;
    final sure = await confirmDestructive(
      context,
      title: 'Delete contact?',
      message:
          '${name.isEmpty ? 'This contact' : name} is removed from the phone '
          'and its account.',
    );
    if (!sure || !mounted) return;
    if (await attempt(
      context,
      'delete the contact',
      () => _services.contacts.delete(contact),
    )) {
      await _services.directory.reload();
      if (mounted) Navigator.pop(context);
    }
  }

  void _open(String uri) => unawaited(
    attempt(context, 'open it', () => _services.android.openUri(uri)),
  );

  Widget _phone(Field phone) => ListTile(
    leading: const Icon(Icons.phone),
    title: Text(phone.value),
    subtitle: Text(phone.typeName(FieldKind.phone)),
    onTap: () => dial(context, _services.android, phone.value),
    onLongPress: () => blockNumber(context, _services, phone.value),
    trailing: IconButton(
      tooltip: 'Message ${phone.value}',
      icon: const Icon(Icons.message),
      onPressed: () => _services.message(context, phone.value),
    ),
  );

  Widget _info(IconData icon, String text, String label, [String? uri]) =>
      ListTile(
        leading: Icon(icon),
        title: Text(text),
        subtitle: Text(label),
        onTap: uri == null ? null : () => _open(uri),
      );

  /// What two apps synced for the same contact is shown once.
  List<Field> _distinct(
    List<Field> fields, [
    bool Function(String, String) same = _sameText,
  ]) {
    final kept = <Field>[];
    for (final field in fields) {
      if (!kept.any((k) => same(k.value, field.value))) kept.add(field);
    }
    return kept;
  }

  static bool _sameText(String a, String b) =>
      a.trim().toLowerCase() == b.trim().toLowerCase();

  Widget _body(Contact contact) => ListView(
    padding: EdgeInsets.only(
      bottom: MediaQuery.paddingOf(context).bottom + AppSpacing.lg,
    ),
    children: [
      Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          children: [
            CircleAvatar(
              radius: 56,
              foregroundImage: contact.photo == null
                  ? null
                  : MemoryImage(contact.photo!),
              child: const Icon(Icons.person, size: 56),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              contact.displayName.isEmpty ? '(No name)' : contact.displayName,
              style: Theme.of(context).textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
      for (final phone in _distinct(contact.phones, sameNumber)) _phone(phone),
      for (final email in _distinct(contact.emails))
        _info(
          Icons.email,
          email.value,
          email.typeName(FieldKind.email),
          'mailto:${email.value}',
        ),
      for (final address in _distinct(contact.addresses))
        _info(
          Icons.place,
          address.value,
          address.typeName(FieldKind.address),
          'geo:0,0?q=${Uri.encodeComponent(address.value)}',
        ),
      if (contact.birthday.isNotEmpty)
        _info(Icons.cake, contact.birthday, 'Birthday'),
      if (contact.company.isNotEmpty)
        _info(Icons.business, contact.company, 'Company'),
      if (contact.note.isNotEmpty) _info(Icons.notes, contact.note, 'Note'),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final contact = _contact;
    return Scaffold(
      appBar: AppBar(
        actions: [
          if (contact != null) ...[
            IconButton(
              tooltip: contact.starred
                  ? 'Remove from favourites'
                  : 'Add to favourites',
              icon: Icon(contact.starred ? Icons.star : Icons.star_border),
              onPressed: () => _star(contact),
            ),
            if (contact.rawId != null)
              IconButton(
                tooltip: 'Edit',
                icon: const Icon(Icons.edit),
                onPressed: () => _edit(contact),
              ),
            IconButton(
              tooltip: 'Share',
              icon: const Icon(Icons.share),
              onPressed: () => attempt(
                context,
                'share the contact',
                () => _services.android.share(
                  _services.contacts.vcardUri(contact.lookupKey),
                  'text/x-vcard',
                ),
              ),
            ),
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete),
              onPressed: () => _delete(contact),
            ),
          ],
        ],
      ),
      body: contact != null
          ? _body(contact)
          : _loading
          ? const Center(child: CircularProgressIndicator())
          : Empty(
              icon: Icons.person_off,
              title: 'Contact not available',
              message: _error == null
                  ? 'It was deleted. Go back to the list.'
                  : '$_error Go back and try again.',
            ),
    );
  }
}
