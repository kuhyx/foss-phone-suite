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
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 320, maxWidth: 360),
      child: Column(
        children: [
          for (final row in _rows)
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (key, letters) in row)
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                        onTap: () => onKey(key),
                        onLongPress: switch (key) {
                          '0' => () => onKey('+'),
                          '1' => onLongOne,
                          _ => null,
                        },
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Column(
                            children: [
                              Text(key, style: style.headlineSmall),
                              Text(letters, style: style.labelSmall),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
