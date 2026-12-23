import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/access.dart';
import 'package:suite_phone/app/attempt.dart';
import 'package:suite_phone/app/services.dart';
import 'package:suite_phone/contacts/contact.dart';
import 'package:suite_phone/contacts/directory.dart';
import 'package:suite_phone/contacts/edit_fields.dart';

/// Adds a contact, or edits the rows of one that the app shows.
class EditPage extends StatefulWidget {
  const new({
    required this.services,
    this.contact,
    this.number = '',
    super.key,
  });

  final Services services;

  /// Null for a new contact.
  final Contact? contact;

  /// Filled into a new contact, e.g. from the call log.
  final String number;

  @override
  State<EditPage> createState() => _EditPageState();
}

class _EditPageState extends State<EditPage> {
  late final Contact _before = widget.contact ?? const Contact();
  late final _given = TextEditingController(text: _before.given);
  late final _middle = TextEditingController(text: _before.middle);
  late final _family = TextEditingController(text: _before.family);
  late final _company = TextEditingController(text: _before.company);
  late final _birthday = TextEditingController(text: _before.birthday);
  late final _note = TextEditingController(text: _before.note);
  late final Map<FieldKind, List<FieldInput>> _fields = {
    for (final kind in FieldKind.values)
      kind: [
        for (final field in _before.fields(kind).where((f) => !f.readOnly))
          FieldInput(field),
      ],
  };
  late Uint8List? _photo = _before.photo;
  List<Account> _accounts = const [Account()];
  var _account = const Account();
  var _dirty = false;
  var _saving = false;

  Services get _services => widget.services;
  bool get _isNew => widget.contact == null;

  @override
  void initState() {
    super.initState();
    if (_isNew) {
      _fields[FieldKind.phone]!.add(FieldInput(Field(widget.number, type: 2)));
      _dirty = widget.number.isNotEmpty;
      unawaited(_loadAccounts());
    }
  }

  Future<void> _loadAccounts() async {
    try {
      final accounts = await _services.contacts.accounts();
      if (mounted) {
        setState(() {
          _accounts = accounts;
          _account = accounts.first;
        });
      }
    } on PlatformException {
      // Without permission yet: the phone itself is always possible.
    }
  }

  @override
  void dispose() {
    for (final controller in [
      _given,
      _middle,
      _family,
      _company,
      _birthday,
      _note,
    ]) {
      controller.dispose();
    }
    for (final input in _fields.values.expand((list) => list)) {
      input.dispose();
    }
    super.dispose();
  }

  void _changed() {
    if (!_dirty) setState(() => _dirty = true);
  }

  Contact _after() => Contact(
    id: _before.id,
    lookupKey: _before.lookupKey,
    rawId: _before.rawId,
    given: _given.text.trim(),
    middle: _middle.text.trim(),
    family: _family.text.trim(),
    phones: [for (final i in _fields[FieldKind.phone]!) i.field],
    emails: [for (final i in _fields[FieldKind.email]!) i.field],
    addresses: [for (final i in _fields[FieldKind.address]!) i.field],
    company: _company.text.trim(),
    birthday: _birthday.text.trim(),
    note: _note.text.trim(),
    photo: _photo,
  );

  Future<void> _save() async {
    if (_saving) return;
    final after = _after();
    if (_isNew && after.isEmpty) {
      showError(context, 'Type a name or a number first.');
      return;
    }
    // From here on, so that a second tap does not add the contact twice.
    setState(() => _saving = true);
    final allowed = await ensurePermissions(context, _services.android, [
      readContacts,
      writeContacts,
    ], 'To save, Phone needs access to your contacts.');
    if (!mounted) return;
    final saved =
        allowed &&
        await attempt(
          context,
          'save the contact',
          () => _isNew
              ? _services.contacts.create(after, _account)
              : _services.contacts.update(_before, after),
        );
    if (saved) await _services.directory.reload();
    if (!mounted) return;
    setState(() => _saving = false);
    if (saved) Navigator.pop(context);
  }

  Future<void> _pickPhoto() => attempt(context, 'open the picture', () async {
    final picked = await _services.android.pickImage();
    if (picked == null || !mounted) return;
    setState(() {
      _photo = picked;
      _dirty = true;
    });
  });

  Future<void> _pickBirthday() async {
    final now = DateTime.now();
    final first = DateTime(1900);
    final typed = DateTime.tryParse(_birthday.text);
    final fits = typed != null && !typed.isBefore(first) && !typed.isAfter(now);
    final day = await showDatePicker(
      context: context,
      initialDate: fits ? typed : DateTime(1990),
      firstDate: first,
      lastDate: now,
    );
    if (day == null || !mounted) return;
    _birthday.text = day.toIso8601String().split('T').first;
    _changed();
  }

  Future<void> _leave() async {
    final discard = await confirmDestructive(
      context,
      title: 'Discard changes?',
      message: 'What you typed is not saved.',
      confirmLabel: 'Discard',
    );
    if (discard && mounted) Navigator.pop(context);
  }

  Widget _text(
    TextEditingController controller,
    String label, {
    int? lines = 1,
    Widget? suffix,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: TextField(
      controller: controller,
      maxLines: lines,
      textCapitalization: TextCapitalization.words,
      decoration: InputDecoration(labelText: label, suffixIcon: suffix),
      onChanged: (_) => _changed(),
    ),
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_dirty,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) unawaited(_leave());
    },
    child: Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? 'New contact' : 'Edit contact'),
        actions: [
          IconButton(
            tooltip: 'Save',
            icon: const Icon(Icons.check),
            onPressed: _saving ? null : _save,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.md,
          MediaQuery.paddingOf(context).bottom + AppSpacing.lg,
        ),
        // A Column, not a lazy list: scrolled-away fields keep their state.
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: CircleAvatar(
                radius: 48,
                foregroundImage: _photo == null ? null : MemoryImage(_photo!),
                child: const Icon(Icons.person, size: 48),
              ),
            ),
            OverflowBar(
              alignment: MainAxisAlignment.center,
              children: [
                TextButton(
                  onPressed: _pickPhoto,
                  child: const Text('Choose photo'),
                ),
                // Another app's photo cannot be removed, only covered.
                if (_photo != null &&
                    (_photo != _before.photo || _before.photoId != null))
                  TextButton(
                    onPressed: () => setState(() {
                      _photo = null;
                      _dirty = true;
                    }),
                    child: const Text('Remove photo'),
                  ),
              ],
            ),
            if (_isNew)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: DropdownButtonFormField<Account>(
                  key: ValueKey(_accounts.length),
                  initialValue: _account,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Save to'),
                  items: [
                    for (final account in _accounts)
                      DropdownMenuItem(
                        value: account,
                        child: Text(
                          account.label,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (account) => _account = account!,
                ),
              ),
            _text(_given, 'First name'),
            _text(_middle, 'Middle name'),
            _text(_family, 'Last name'),
            _text(_company, 'Company'),
            for (final kind in FieldKind.values)
              FieldEditor(
                kind: kind,
                inputs: _fields[kind]!,
                onChanged: () => setState(() => _dirty = true),
              ),
            _text(
              _birthday,
              'Birthday (YYYY-MM-DD)',
              suffix: IconButton(
                tooltip: 'Pick a date',
                icon: const Icon(Icons.calendar_month),
                onPressed: _pickBirthday,
              ),
            ),
            _text(_note, 'Note', lines: null),
          ],
        ),
      ),
    ),
  );
}
