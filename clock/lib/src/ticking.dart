import 'dart:async';

import 'package:clock/clock.dart';
import 'package:material_ui/material_ui.dart';

/// Rebuilds [builder] with the time every so often, but not while the app is out of sight.
class Ticking extends StatefulWidget {
  const new({required this.builder, this.every = const Duration(seconds: 1), super.key});

  final Widget Function(BuildContext context, DateTime now) builder;

  /// Null stands still.
  final Duration? every;

  @override
  State<Ticking> createState() => _TickingState();
}

class _TickingState extends State<Ticking> {
  late final AppLifecycleListener _lifecycle;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onShow: _start, onHide: () => _timer?.cancel());
    _start();
  }

  @override
  void didUpdateWidget(Ticking old) {
    super.didUpdateWidget(old);
    if (old.every != widget.every) _start();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _timer?.cancel();
    super.dispose();
  }

  void _start() {
    _timer?.cancel();
    final every = widget.every;
    _timer = every == null ? null : Timer.periodic(every, (_) => setState(() {}));
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, clock.now());
}
