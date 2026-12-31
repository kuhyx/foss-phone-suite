import 'package:design_system/design_system.dart';
import 'package:kuhy_clock/src/countdown.dart';
import 'package:material_ui/material_ui.dart';

/// Digits typed as hours, minutes and seconds, filling up from the right like on a microwave oven.
class TimerKeypad extends StatefulWidget {
  const new({required this.onStart, this.trailing, super.key});

  final Future<void> Function(Duration length, String label) onStart;

  /// Stands beside the Start button.
  final Widget? trailing;

  @override
  State<TimerKeypad> createState() => _TimerKeypadState();
}

class _TimerKeypadState extends State<TimerKeypad> {
  final _label = TextEditingController();
  String _digits = '';

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  List<String> get _parts {
    final all = _digits.padLeft(6, '0');
    return [all.substring(0, 2), all.substring(2, 4), all.substring(4)];
  }

  Duration get _length {
    final [hours, minutes, seconds] = [for (final part in _parts) int.parse(part)];
    return Duration(hours: hours, minutes: minutes, seconds: seconds);
  }

  void _type(String digits) => setState(() {
    final all = _digits + digits;
    // Zeros in front say nothing, and six digits are all there is room for.
    if (all.length <= 6) _digits = all.replaceFirst(RegExp('^0+'), '');
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final [hours, minutes, seconds] = _parts;
    final started = _length > Duration.zero;
    return Center(
      child: SingleChildScrollView(
        // Without a button of its own beside Start, leave room for the page's way back.
        padding:
            const EdgeInsets.all(AppSpacing.md) + (widget.trailing == null ? AppPage.room : EdgeInsets.zero),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            children: [
              FittedBox(child: Text('${hours}h ${minutes}m ${seconds}s', style: text.displayMedium)),
              const SizedBox(height: AppSpacing.md),
              for (final row in const ['123', '456', '789'])
                Row(children: [for (final digit in row.split('')) _key(digit)]),
              Row(
                children: [
                  _key('00'),
                  _key('0'),
                  Expanded(
                    child: IconButton(
                      tooltip: 'Delete',
                      icon: const Icon(Icons.backspace_outlined),
                      onPressed: _digits.isEmpty
                          ? null
                          : () => setState(() => _digits = _digits.substring(0, _digits.length - 1)),
                      onLongPress: () => setState(() => _digits = ''),
                    ),
                  ),
                ],
              ),
              TextField(
                controller: _label,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Label'),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: started ? () => widget.onStart(_length, _label.text.trim()) : null,
                      icon: const Icon(Icons.play_arrow),
                      label: Text(started ? 'Start ${lengthText(_length)}' : 'Start'),
                    ),
                  ),
                  ?widget.trailing,
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _key(String digits) => Expanded(
    child: SizedBox(
      height: AppSpacing.xxl + AppSpacing.lg,
      child: AppButton.floating(
        label: digits,
        quiet: true,
        onPressed: () => _type(digits),
        sign: Text(digits),
      ),
    ),
  );
}
