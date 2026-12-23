import 'dart:async';

import 'package:kuhy_diagnostics/src/check.dart';
import 'package:kuhy_diagnostics/src/device.dart';
import 'package:kuhy_diagnostics/src/pages/check_page.dart';
import 'package:material_ui/material_ui.dart';

/// Waits for power on the cable.
class ChargingPage extends StatefulWidget {
  const new({required this.device, super.key});

  final Device device;

  @override
  State<ChargingPage> createState() => _ChargingPageState();
}

class _ChargingPageState extends State<ChargingPage> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) => unawaited(_look()));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  Future<void> _look() async {
    final battery = await widget.device.battery();
    if (mounted && battery.plugged) context.leave(const Result.passed('Power arrives'));
  }

  @override
  Widget build(BuildContext context) =>
      const TickPage(check: Check.charging, ticks: {'Power arrives': false});
}
