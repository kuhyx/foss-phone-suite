import 'dart:async';
import 'dart:math';

import 'package:kuhy_diagnostics/src/check.dart';
import 'package:kuhy_diagnostics/src/device.dart';
import 'package:kuhy_diagnostics/src/pages/check_page.dart';
import 'package:material_ui/material_ui.dart';

/// Watches the two sensors over the screen while a hand covers them.
class LightPage extends StatefulWidget {
  const new({required this.device, super.key});

  final Device device;

  @override
  State<LightPage> createState() => _LightPageState();
}

class _LightPageState extends State<LightPage> {
  /// Proximity sensors only tell near from far; a hand on the glass is under this many cm.
  static const _near = 3;

  final List<double> _distances = [];
  final List<double> _lights = [];
  bool _hasProximity = true;
  bool _hasLight = true;

  @override
  void initState() {
    super.initState();
    unawaited(_watch());
  }

  Future<void> _watch() async {
    const time = Duration(milliseconds: 200);
    while (mounted) {
      final distances = await widget.device.samples(Sensor.proximity, time);
      final lights = await widget.device.samples(Sensor.light, time);
      if (!mounted) return;
      if (distances == null && lights == null) return context.leave(const Result.absent());
      setState(() {
        _hasProximity = distances != null;
        _hasLight = lights != null;
        _distances.addAll([...?distances].map((reading) => reading.first));
        _lights.addAll([...?lights].map((reading) => reading.first));
      });
      if (_ticks.values.every((seen) => seen)) return context.leave(Result.passed(_note));
    }
  }

  double get _darkest => _lights.reduce(min);
  double get _brightest => _lights.reduce(max);

  String get _note => [
    if (_hasProximity) 'Feels the hand',
    if (_hasLight) 'light from ${_darkest.round()} to ${_brightest.round()} lx',
  ].join(', ');

  Map<String, bool> get _ticks => {
    if (_hasProximity) ...{
      'Hand is near': _distances.any((distance) => distance < _near),
      'Hand is away': _distances.any((distance) => distance >= _near),
    },
    if (_hasLight) 'Gets darker under the hand': _lights.isNotEmpty && _darkest * 2 < _brightest,
  };

  @override
  Widget build(BuildContext context) => TickPage(check: Check.light, ticks: _ticks);
}
