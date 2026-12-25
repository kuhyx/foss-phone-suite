import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

const _rows = [
  [('1', 'voicemail'), ('2', 'ABC'), ('3', 'DEF')],
  [('4', 'GHI'), ('5', 'JKL'), ('6', 'MNO')],
  [('7', 'PQRS'), ('8', 'TUV'), ('9', 'WXYZ')],
  [('*', ''), ('0', '+'), ('#', '')],
];

/// The twelve keys. Holding 0 types +, holding 1 calls voicemail.
class KeyPad extends StatelessWidget {
  const new({required this.onKey, this.onLongOne, super.key});

  final ValueChanged<String> onKey;
  final VoidCallback? onLongOne;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxHeight: 320, maxWidth: 360),
    child: LayoutBuilder(
      builder: (context, box) {
        // Big keys only where each row has the height for them.
        final style =
            box.maxHeight / _rows.length - AppSpacing.xs >= AppButtonSize.big
            ? AppButton.big
            : null;
        return Column(
          children: [
            for (final row in _rows)
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (key, letters) in row)
                      Expanded(child: _key(key, letters, style)),
                  ],
                ),
              ),
          ],
        );
      },
    ),
  );

  Widget _key(String key, String letters, ButtonStyle? style) => Padding(
    padding: const EdgeInsets.all(AppSpacing.xs / 2),
    // one-look: a dial pad key is big where there is room
    child: OutlinedButton(
      style: style,
      onPressed: () => onKey(key),
      onLongPress: switch (key) {
        '0' => () => onKey('+'),
        '1' => onLongOne,
        _ => null,
      },
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(children: [Text(key), Text(letters)]),
      ),
    ),
  );
}
