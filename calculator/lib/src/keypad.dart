import 'package:design_system/design_system.dart';
import 'package:kuhy_calculator/src/calculator.dart';
import 'package:material_ui/material_ui.dart';

/// One key: what it shows, what a screen reader says, and what it does.
class CalcKey {
  const new _(this.label, this.apply, {this.spoken, this.icon, this.main = false});

  new _types(String label, {String? text, String? spoken})
    : this._(label, (c) => c.type(text ?? label), spoken: spoken);

  final String label;
  final void Function(Calculator calculator) apply;
  final String? spoken;
  final IconData? icon;

  /// One of the two gold keys: all clear and equals.
  final bool main;
}

CalcKey _digit(String digit) => CalcKey._types(digit);
CalcKey _operator(String symbol, {required String spoken}) => CalcKey._types(symbol, spoken: spoken);
CalcKey _function(String label, {String? text, String? spoken}) =>
    CalcKey._types(label, text: text ?? '$label(', spoken: spoken);

final List<List<CalcKey>> _basic = [
  [
    CalcKey._('AC', (c) => c.clear(), spoken: 'All clear', main: true),
    CalcKey._('( )', (c) => c.typeBracket(), spoken: 'Bracket'),
    _operator('%', spoken: 'Percent'),
    _operator('÷', spoken: 'Divided by'),
  ],
  [_digit('7'), _digit('8'), _digit('9'), _operator('×', spoken: 'Times')],
  [_digit('4'), _digit('5'), _digit('6'), _operator('−', spoken: 'Minus')],
  [_digit('1'), _digit('2'), _digit('3'), _operator('+', spoken: 'Plus')],
  [
    _digit('0'),
    CalcKey._types('.', spoken: 'Point'),
    CalcKey._('⌫', (c) => c.backspace(), spoken: 'Backspace', icon: Icons.backspace_outlined),
    CalcKey._('=', (c) => c.equals(), spoken: 'Equals', main: true),
  ],
];

final List<List<CalcKey>> _scientific = [
  [
    _function('√', text: '√', spoken: 'Square root'),
    _function('π', text: 'π', spoken: 'Pi'),
    _function('xʸ', text: '^', spoken: 'To the power'),
    _function('x!', text: '!', spoken: 'Factorial'),
  ],
  [
    _function('sin', spoken: 'Sine'),
    _function('cos', spoken: 'Cosine'),
    _function('tan', spoken: 'Tangent'),
    _function('e', text: 'e'),
  ],
  [
    _function('sin⁻¹', spoken: 'Inverse sine'),
    _function('cos⁻¹', spoken: 'Inverse cosine'),
    _function('tan⁻¹', spoken: 'Inverse tangent'),
    _function('x²', text: '^2', spoken: 'Squared'),
  ],
  [
    _function('ln', spoken: 'Natural logarithm'),
    _function('log', spoken: 'Logarithm'),
    _function('eˣ', text: 'e^', spoken: 'E to the power'),
    _function('1/x', text: '^−1', spoken: 'One over'),
  ],
];

/// The keys: scientific ones above the digits, or beside them when [wide].
class Keypad extends StatelessWidget {
  const new({required this.wide, required this.scientific, required this.onKey, super.key});

  final bool wide;
  final bool scientific;
  final ValueChanged<CalcKey> onKey;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(AppSpacing.xs),
    child: Builder(
      builder: (context) {
        final shown = [if (!wide && scientific) ..._scientific, ..._basic];
        return wide
            ? Row(
                children: [
                  Expanded(child: _grid(_scientific)),
                  Expanded(child: _grid(shown)),
                ],
              )
            : _grid(shown);
      },
    ),
  );

  Widget _grid(List<List<CalcKey>> rows) => Column(
    children: [
      for (final row in rows)
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final key in row)
                Expanded(
                  child: _KeyButton(calcKey: key, onPressed: () => onKey(key)),
                ),
            ],
          ),
        ),
    ],
  );
}

class _KeyButton extends StatelessWidget {
  const new({required this.calcKey, required this.onPressed});

  final CalcKey calcKey;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final icon = calcKey.icon;
    return AppButton.floating(
      label: calcKey.spoken ?? calcKey.label,
      quiet: !calcKey.main,
      onPressed: onPressed,
      sign: icon != null ? Icon(icon) : Text(calcKey.label),
    );
  }
}
