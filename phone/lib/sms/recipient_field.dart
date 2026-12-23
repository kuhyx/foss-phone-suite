import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/sms/recipients.dart';

/// Asks whom to write to, with the people chosen for a group above it.
class RecipientField extends StatefulWidget {
  const new({
    required this.query,
    required this.group,
    required this.onChanged,
    required this.onEnter,
    required this.onRemove,
    super.key,
  });

  final TextEditingController query;
  final List<Recipient> group;
  final VoidCallback onChanged;

  /// Whether Enter chose somebody. If not, the keyboard makes room for the
  /// list.
  final bool Function() onEnter;
  final ValueChanged<Recipient> onRemove;

  @override
  State<RecipientField> createState() => _RecipientFieldState();
}

class _RecipientFieldState extends State<RecipientField> {
  final _focus = FocusNode();
  var _digits = false;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _switchKeys() {
    setState(() => _digits = !_digits);
    // Android asks which keys to show only when a field takes the focus.
    _focus.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    bottom: false,
    minimum: const EdgeInsets.fromLTRB(
      AppSpacing.md,
      0,
      AppSpacing.md,
      AppSpacing.sm,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // One line, because held sideways the phone has no room for more. It
        // shows the end, where the newest one is.
        if (widget.group.isNotEmpty)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            reverse: true,
            child: Row(
              spacing: AppSpacing.sm,
              children: [
                for (final recipient in widget.group)
                  InputChip(
                    label: Text(recipient.label),
                    deleteButtonTooltipMessage: 'Remove ${recipient.label}',
                    onDeleted: () => widget.onRemove(recipient),
                  ),
              ],
            ),
          ),
        TextField(
          controller: widget.query,
          focusNode: _focus,
          autofocus: true,
          autocorrect: false,
          keyboardType: _digits ? TextInputType.phone : TextInputType.text,
          textInputAction: TextInputAction.go,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: 'Name or number',
            suffixIcon: IconButton(
              tooltip: _digits ? 'Letter keys' : 'Number keys',
              onPressed: _switchKeys,
              icon: Icon(_digits ? Icons.keyboard : Icons.dialpad),
            ),
          ),
          onChanged: (_) => widget.onChanged(),
          onEditingComplete: () {
            if (!widget.onEnter()) _focus.unfocus();
          },
        ),
      ],
    ),
  );
}
