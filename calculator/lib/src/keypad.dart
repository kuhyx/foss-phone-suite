import 'package:design_system/design_system.dart';
import 'package:kuhy_calculator/src/calculator.dart';
import 'package:material_ui/material_ui.dart';

enum _Look { digit, operator, action, function }

/// One key: what it shows, what a screen reader says, and what it does.
class CalcKey {
  const new _(this.label, this._look, this.apply, {this.spoken, this.icon});

  new _types(String label, _Look look, {String? text, String? spoken})
    : this._(label, look, (c) => c.type(text ?? label), spoken: spoken);

  final String label;
  final _Look _look;
  final void Function(Calculator calculator) apply;
  final String? spoken;
  final IconData? icon;
}

CalcKey _digit(String digit) => CalcKey._types(digit, _Look.digit);
CalcKey _operator(String symbol, String spoken) => CalcKey._types(symbol, _Look.operator, spoken: spoken);
CalcKey _function(String label, {String? text, String? spoken}) =>
    CalcKey._types(label, _Look.function, text: text ?? '$label(', spoken: spoken);

final List<List<CalcKey>> _basic = [
  [
    CalcKey._('AC', _Look.action, (c) => c.clear(), spoken: 'All clear'),
    CalcKey._('( )', _Look.operator, (c) => c.typeBracket(), spoken: 'Bracket'),
    _operator('%', 'Percent'),
    _operator('÷', 'Divided by'),
  ],
  [_digit('7'), _digit('8'), _digit('9'), _operator('×', 'Times')],
  [_digit('4'), _digit('5'), _digit('6'), _operator('−', 'Minus')],
  [_digit('1'), _digit('2'), _digit('3'), _operator('+', 'Plus')],
  [
    _digit('0'),
    CalcKey._types('.', _Look.digit, spoken: 'Point'),
    CalcKey._('⌫', _Look.digit, (c) => c.backspace(), spoken: 'Backspace', icon: Icons.backspace_outlined),
    CalcKey._('=', _Look.action, (c) => c.equals(), spoken: 'Equals'),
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
    child: LayoutBuilder(
      builder: (context, box) {
        final shown = [if (!wide && scientific) ..._scientific, ..._basic];
        // Big keys only where each row has the height for them.
        final style = box.maxHeight / shown.length - AppSpacing.xs >= AppButtonSize.big
            ? AppButton.big
            : null;
        return wide
            ? Row(
                children: [
                  Expanded(child: _grid(_scientific, style)),
                  Expanded(child: _grid(shown, style)),
                ],
              )
            : _grid(shown, style);
      },
    ),
  );

  Widget _grid(List<List<CalcKey>> rows, ButtonStyle? style) => Column(
    children: [
      for (final row in rows)
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final key in row)
                Expanded(
                  child: _KeyButton(calcKey: key, style: style, onPressed: () => onKey(key)),
                ),
            ],
          ),
        ),
    ],
  );
}

class _KeyButton extends StatelessWidget {
  const new({required this.calcKey, required this.style, required this.onPressed});

  final CalcKey calcKey;
  final ButtonStyle? style;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final icon = calcKey.icon;
    final label = icon != null
        ? Icon(icon, semanticLabel: calcKey.spoken)
        : Text(calcKey.label, semanticsLabel: calcKey.spoken);
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.xs / 2),
      child: switch (calcKey._look) {
        // one-look: a keypad key is big where there is room
        _Look.digit => OutlinedButton(style: style, onPressed: onPressed, child: label),
        // one-look: a keypad key is big where there is room
        _Look.operator || _Look.function => TextButton(style: style, onPressed: onPressed, child: label),
        // one-look: a keypad key is big where there is room
        _Look.action => FilledButton(style: style, onPressed: onPressed, child: label),
      },
    );
  }
}
