import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/contacts/contact.dart';

/// A phone, email or address being typed.
class FieldInput {
  new(this.original)
    : text = TextEditingController(text: original.value),
      type = original.type;

  final Field original;
  final TextEditingController text;
  int type;

  Field get field => original.copyWith(value: text.text, type: type);

  void dispose() => text.dispose();
}

/// The labelled rows of one [FieldKind], with a button that adds one.
class FieldEditor extends StatelessWidget {
  const new({
    required this.kind,
    required this.inputs,
    required this.onChanged,
    super.key,
  });

  final FieldKind kind;

  /// Changed in place; the owner disposes them.
  final List<FieldInput> inputs;
  final VoidCallback onChanged;

  TextInputType get _keyboard => switch (kind) {
    FieldKind.phone => TextInputType.phone,
    FieldKind.email => TextInputType.emailAddress,
    FieldKind.address => TextInputType.multiline,
  };

  Widget _row(FieldInput input) => Padding(
    key: ObjectKey(input),
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: input.text,
                keyboardType: _keyboard,
                maxLines: kind == FieldKind.address ? null : 1,
                decoration: InputDecoration(labelText: kind.title),
                onChanged: (_) => onChanged(),
              ),
            ),
            IconButton(
              tooltip: 'Remove ${kind.title.toLowerCase()}',
              icon: const Icon(Icons.remove_circle_outline),
              onPressed: () {
                inputs.remove(input);
                onChanged();
              },
            ),
          ],
        ),
        Align(
          alignment: Alignment.centerLeft,
          // As wide as the label, but never wider than the screen.
          child: IntrinsicWidth(
            child: DropdownButtonFormField<int>(
              // A removed row's choice must not pass to the row below it.
              key: ObjectKey(input),
              initialValue: input.type,
              isExpanded: true,
              items: [
                for (final MapEntry(:key, :value) in kind.types.entries)
                  DropdownMenuItem(value: key, child: Text(value)),
                // A custom or unusual label stays selectable.
                if (!kind.types.containsKey(input.original.type))
                  DropdownMenuItem(
                    value: input.original.type,
                    child: Text(
                      input.original.typeName(kind),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (type) {
                input.type = type!;
                onChanged();
              },
            ),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      ...inputs.map(_row),
      TextButton.icon(
        onPressed: () {
          inputs.add(FieldInput(Field('', type: kind.types.keys.first)));
          onChanged();
        },
        icon: const Icon(Icons.add),
        label: Text('Add ${kind.title.toLowerCase()}'),
      ),
    ],
  );
}
