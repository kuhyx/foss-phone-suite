import 'dart:math';

import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:kuhy_diagnostics/src/check.dart';
import 'package:kuhy_diagnostics/src/pages/check_page.dart';
import 'package:material_ui/material_ui.dart';

/// Beeps or flashes a random number of times; the right count is the proof.
class CountPage extends StatefulWidget {
  const new({required this.check, required this.signal, super.key});

  final Check check;

  /// Gives the signal this many times.
  final Future<void> Function(int times) signal;

  @override
  State<CountPage> createState() => _CountPageState();
}

class _CountPageState extends State<CountPage> {
  final int _times = 2 + Random().nextInt(3);
  bool _running = false;
  bool _given = false;

  Future<void> _start() async {
    setState(() => _running = true);
    try {
      await widget.signal(_times);
    } on PlatformException catch (e) {
      if (mounted) context.leave(Result.refused(e));
    }
    if (mounted) {
      setState(() {
        _running = false;
        _given = true;
      });
    }
  }

  void _answer(int counted) => context.leave(
    counted == _times
        ? Result.passed('Counted: $_times/$_times')
        : Result.failed('Counted: $counted/$_times'),
  );

  @override
  Widget build(BuildContext context) => CheckPage(
    check: widget.check,
    body: Center(child: Icon(widget.check.icon, size: AppSpacing.xxl * 2)),
    actions: [
      if (_given && !_running) ...[
        const Text('Count?', textAlign: TextAlign.center),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: AppSpacing.sm,
          children: [for (var i = 0; i <= 5; i++) ActionChip(label: Text('$i'), onPressed: () => _answer(i))],
        ),
      ],
      FilledButton(onPressed: _running ? null : _start, child: Text(_given ? 'Again' : 'Start')),
    ],
  );
}
