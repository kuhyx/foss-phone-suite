import 'package:material_ui/material_ui.dart';

/// Asks for one line of text; null when cancelled. [validate] returns an error to show, or null.
Future<String?> promptText(
  BuildContext context, {
  required String title,
  String initial = '',
  String action = 'Save',
  String? Function(String value)? validate,
}) => showDialog<String>(
  context: context,
  builder: (_) => _TextPrompt(title: title, initial: initial, action: action, validate: validate),
);

class _TextPrompt extends StatefulWidget {
  const new({required this.title, required this.initial, required this.action, required this.validate});

  final String title;
  final String initial;
  final String action;
  final String? Function(String value)? validate;

  @override
  State<_TextPrompt> createState() => _TextPromptState();
}

class _TextPromptState extends State<_TextPrompt> {
  late final _text = TextEditingController(text: widget.initial)
    ..selection = TextSelection(baseOffset: 0, extentOffset: widget.initial.length);
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _text.text.trim();
    final error = widget.validate?.call(value);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _text,
      autofocus: true,
      decoration: InputDecoration(errorText: _error),
      onSubmitted: (_) => _submit(),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
      FilledButton(onPressed: _submit, child: Text(widget.action)),
    ],
  );
}
