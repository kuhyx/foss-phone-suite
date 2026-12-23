import 'dart:math';

import 'package:design_system/design_system.dart';
import 'package:kuhy_diagnostics/src/check.dart';
import 'package:kuhy_diagnostics/src/pages/check_page.dart';
import 'package:material_ui/material_ui.dart';

/// Counts how many fingers the glass can tell apart.
class FingersPage extends StatefulWidget {
  const new({super.key});

  @override
  State<FingersPage> createState() => _FingersPageState();
}

class _FingersPageState extends State<FingersPage> {
  static const _wanted = 5;

  final Set<int> _down = {};
  int _most = 0;

  void _press(PointerEvent event) {
    _down.add(event.pointer);
    setState(() => _most = max(_most, _down.length));
    if (_most == _wanted) context.leave(const Result.passed('Tells five fingers apart'));
  }

  /// Fingers also lift after the page is gone; only the most at once is shown, so nothing redraws.
  void _lift(PointerEvent event) => _down.remove(event.pointer);

  @override
  Widget build(BuildContext context) => CheckPage(
    check: Check.fingers,
    body: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _press,
      onPointerUp: _lift,
      onPointerCancel: _lift,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: Theme.of(context).dividerColor),
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        child: Center(child: Text('$_most', style: Theme.of(context).textTheme.displayLarge)),
      ),
    ),
    actions: [
      FilledButton.tonal(
        onPressed: () => context.leave(Result.failed('Tells only $_most fingers apart')),
        child: const Text('It does not see more'),
      ),
    ],
  );
}
