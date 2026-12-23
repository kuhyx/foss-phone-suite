import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/android.dart';
import 'package:suite_phone/contacts/avatar.dart';
import 'package:suite_phone/sms/outgoing.dart';
import 'package:suite_phone/sms/recipients.dart';

/// Somebody to write to.
class RecipientRow extends StatelessWidget {
  const new({
    required this.android,
    required this.recipient,
    required this.onTap,
    this.title,
    this.selected = false,
    super.key,
  });

  final Android android;
  final Recipient recipient;
  final VoidCallback onTap;

  /// Shown instead of the name.
  final String? title;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final names = recipient.names;
    return ListTile(
      selected: selected,
      selectedTileColor: colors.secondaryContainer,
      selectedColor: colors.onSecondaryContainer,
      leading: selected
          ? const CircleAvatar(
              child: Icon(Icons.check, semanticLabel: 'Selected'),
            )
          : Avatar(
              android: android,
              name: names.firstOrNull ?? '',
              photoUri: recipient.photoUri,
            ),
      title: Text(
        title ?? recipient.label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: names.isEmpty ? null : Text(recipient.number),
      onTap: onTap,
    );
  }
}

/// What will be sent to whoever is chosen, in one line.
class ToSend extends StatelessWidget {
  const new({required this.text, required this.files, super.key});

  final String text;
  final List<OutgoingFile> files;

  @override
  Widget build(BuildContext context) {
    final line = text.trim().replaceAll(RegExp(r'\s+'), ' ');
    final count = files.length == 1 ? '1 file' : '${files.length} files';
    return ListTile(
      leading: const Icon(Icons.shortcut),
      title: Text(
        'To send: ${line.isEmpty ? count : line}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: line.isEmpty || files.isEmpty ? null : Text(count),
    );
  }
}
