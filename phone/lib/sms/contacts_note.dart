import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/services.dart';
import 'package:suite_phone/contacts/directory.dart';

/// Says why no contacts are offered, and what to do about it.
class ContactsNote extends StatefulWidget {
  const new({required this.services, super.key});

  final Services services;

  @override
  State<ContactsNote> createState() => _ContactsNoteState();
}

class _ContactsNoteState extends State<ContactsNote> {
  /// Until this is known, nothing is wrong.
  var _allowed = true;
  var _refused = false;

  Services get _services => widget.services;

  @override
  void initState() {
    super.initState();
    unawaited(_check());
  }

  Future<void> _check() async {
    final allowed = await _services.android.hasPermissions([readContacts]);
    if (mounted) setState(() => _allowed = allowed);
  }

  Future<void> _ask() async {
    final allowed = await _services.android.requestPermissions([readContacts]);
    if (mounted) setState(() => _refused = !allowed);
    await _services.directory.reload();
  }

  @override
  Widget build(BuildContext context) {
    final directory = _services.directory;
    final error = directory.error;
    if (error == null && (directory.loaded || _allowed)) {
      return const SizedBox.shrink();
    }
    return SafeArea(
      top: false,
      bottom: false,
      child: Card(
        margin: const EdgeInsets.all(AppSpacing.sm),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                error == null
                    ? 'To find people by name, Phone needs access to your '
                          'contacts. You can still type a number.'
                    : 'Contacts could not be read. $error',
              ),
              OverflowBar(
                alignment: MainAxisAlignment.end,
                spacing: AppSpacing.sm,
                overflowAlignment: OverflowBarAlignment.end,
                children: [
                  if (_refused)
                    TextButton(
                      onPressed: _services.android.openAppSettings,
                      child: const Text('Open settings'),
                    ),
                  FilledButton(
                    onPressed: error == null ? _ask : directory.reload,
                    child: Text(error == null ? 'Allow' : 'Try again'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
