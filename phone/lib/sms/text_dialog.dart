import 'package:material_ui/material_ui.dart';

/// Asks for a line of text; null when the user backs out.
Future<String?> askForText(
  BuildContext context, {
  required String title,
  required String action,
  String text = '',
}) => showDialog<String>(
  context: context,
  builder: (_) => _TextDialog(title, action, text),
);

class _TextDialog extends StatefulWidget {
  const new(this.title, this.action, this.text);

  final String title;
  final String action;
  final String text;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final _field = TextEditingController(text: widget.text);

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.title),
    content: TextField(
      controller: _field,
      autofocus: true,
      minLines: 1,
      maxLines: 4,
      textCapitalization: TextCapitalization.sentences,
      onChanged: (_) => setState(() {}),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _field.text.trim().isEmpty
            ? null
            : () => Navigator.pop(context, _field.text.trim()),
        child: Text(widget.action),
      ),
    ],
  );
}
