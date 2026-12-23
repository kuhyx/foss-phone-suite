import 'dart:async';

import 'package:flutter/services.dart';
import 'package:kuhy_diagnostics/src/check.dart';
import 'package:kuhy_diagnostics/src/device.dart';
import 'package:kuhy_diagnostics/src/pages/check_page.dart';
import 'package:material_ui/material_ui.dart';

/// Waits for each side button once.
class ButtonsPage extends StatefulWidget {
  const new({required this.device, super.key});

  final Device device;

  @override
  State<ButtonsPage> createState() => _ButtonsPageState();
}

class _ButtonsPageState extends State<ButtonsPage> {
  static final Map<LogicalKeyboardKey, String> _keys = {
    LogicalKeyboardKey.audioVolumeUp: 'Volume up',
    LogicalKeyboardKey.audioVolumeDown: 'Volume down',
  };

  final Set<String> _pressed = {};
  late final StreamSubscription<void> _power;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
    _power = widget.device.screenOffs.listen((_) => _press('Power'));
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    unawaited(_power.cancel());
    super.dispose();
  }

  bool _onKey(KeyEvent event) {
    final name = _keys[event.logicalKey];
    if (name == null) return false;
    _press(name);
    // The volume stays as it is.
    return true;
  }

  void _press(String name) {
    setState(() => _pressed.add(name));
    if (_pressed.length == 3) context.leave(const Result.passed('Volume up, volume down and power'));
  }

  @override
  Widget build(BuildContext context) => TickPage(
    check: Check.buttons,
    ticks: {
      for (final name in [..._keys.values, 'Power']) name: _pressed.contains(name),
    },
  );
}
