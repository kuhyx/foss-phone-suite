import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:kuhy_calculator/src/calculator.dart';
import 'package:kuhy_calculator/src/history_page.dart';
import 'package:kuhy_calculator/src/keypad.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_kit/suite_kit.dart';

/// The line being typed, the result below it, and the keys.
class CalculatorPage extends StatefulWidget {
  const new({required this.calculator, super.key});

  final Calculator calculator;

  @override
  State<CalculatorPage> createState() => _CalculatorPageState();
}

class _CalculatorPageState extends State<CalculatorPage> {
  final _line = TextEditingController();
  final _scroll = ScrollController();
  bool _scientific = false;

  Calculator get _calculator => widget.calculator;

  @override
  void initState() {
    super.initState();
    _calculator.addListener(_show);
  }

  @override
  void dispose() {
    _calculator.removeListener(_show);
    _line.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _show() {
    setState(() {
      _line.value = TextEditingValue(
        text: _calculator.text,
        selection: TextSelection.collapsed(offset: _calculator.cursor),
      );
    });
  }

  void _press(CalcKey key) {
    unawaited(HapticFeedback.selectionClick());
    // The user may have tapped another place in the line since the last key.
    final cursor = _line.selection.baseOffset;
    if (cursor >= 0 && cursor != _calculator.cursor) _calculator.moveCursor(cursor);
    key.apply(_calculator);
  }

  Future<void> _copy(String text) async {
    await Clipboard.setData(ClipboardData(text: text.replaceAll('−', '-')));
    if (mounted) showToast(context, 'Copied $text');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: TextButton(
        onPressed: _calculator.toggleDegrees,
        child: Text(
          _calculator.degrees ? 'DEG' : 'RAD',
          semanticsLabel: _calculator.degrees ? 'Degrees' : 'Radians',
        ),
      ),
      actions: [
        IconButton(
          tooltip: 'History',
          icon: const Icon(Icons.history),
          onPressed: () =>
              Navigator.of(context)
                  .push(MaterialPageRoute<void>(builder: (_) => HistoryPage(calculator: _calculator))),
        ),
        const AboutButton(appName: 'Calculator'),
      ],
    ),
    body: SafeArea(
      child: OrientationBuilder(
        builder: (context, orientation) {
          final wide = orientation == Orientation.landscape;
          return Column(
            children: [
              Expanded(flex: wide ? 2 : 3, child: _display(context)),
              if (!wide)
                IconButton(
                  tooltip: _scientific ? 'Fewer keys' : 'More keys',
                  icon: Icon(_scientific ? Icons.expand_less : Icons.expand_more),
                  onPressed: () => setState(() => _scientific = !_scientific),
                ),
              Expanded(
                flex: 5,
                child: Keypad(wide: wide, scientific: wide || _scientific, onKey: _press),
              ),
            ],
          );
        },
      ),
    ),
  );

  Widget _display(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final error = _calculator.error;
    final result = error ?? _calculator.preview;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      child: LayoutBuilder(
        builder: (context, box) => Column(
          mainAxisAlignment: MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              flex: 3,
              child: TextField(
                controller: _line,
                scrollController: _scroll,
                readOnly: true,
                showCursor: true,
                autofocus: true,
                textAlign: TextAlign.end,
                style: text.displayMedium?.copyWith(fontSize: (box.maxHeight * 0.3).clamp(18, 56)),
                // one-look: the sum is the screen, not a form field
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                ),
              ),
            ),
            Flexible(
              flex: 2,
              child: GestureDetector(
                onLongPress: result == null || error != null ? null : () => _copy(result),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    result ?? '',
                    style: text.headlineMedium?.copyWith(
                      color: error == null ? null : Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
