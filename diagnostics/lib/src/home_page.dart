import 'dart:async';
import 'dart:io';

import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:kuhy_diagnostics/src/automatic.dart';
import 'package:kuhy_diagnostics/src/check.dart';
import 'package:kuhy_diagnostics/src/device.dart';
import 'package:kuhy_diagnostics/src/pages/buttons_page.dart';
import 'package:kuhy_diagnostics/src/pages/camera_page.dart';
import 'package:kuhy_diagnostics/src/pages/charging_page.dart';
import 'package:kuhy_diagnostics/src/pages/count_page.dart';
import 'package:kuhy_diagnostics/src/pages/display_page.dart';
import 'package:kuhy_diagnostics/src/pages/fingerprint_page.dart';
import 'package:kuhy_diagnostics/src/pages/fingers_page.dart';
import 'package:kuhy_diagnostics/src/pages/light_page.dart';
import 'package:kuhy_diagnostics/src/pages/microphone_page.dart';
import 'package:kuhy_diagnostics/src/pages/touch_page.dart';
import 'package:kuhy_diagnostics/src/report.dart';
import 'package:kuhy_diagnostics/src/results.dart';
import 'package:kuhy_diagnostics/src/sound.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_kit/suite_kit.dart';

/// Every check with how it ended, and the buttons that run them.
class HomePage extends StatefulWidget {
  const new({
    required this.results,
    this.device = const Device(),
    this.system = const SuiteSystem(),
    super.key,
  });

  final Results results;
  final Device device;
  final SuiteSystem system;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  /// The check that runs now.
  Check? _current;

  /// Set by the Stop button; the running check ends first.
  bool _stopping = false;

  Results get _results => widget.results;
  Device get _device => widget.device;

  Future<void> _run(List<Check> checks) async {
    _stopping = false;
    for (final check in checks) {
      setState(() => _current = check);
      final result = check.handsOn ? await _open(check) : await _automatic(check);
      if (!mounted) return;
      if (result == null) break;
      _results[check] = result;
      if (_stopping) break;
    }
    setState(() => _current = null);
  }

  Future<Result> _automatic(Check check) async {
    try {
      return await runAutomatic(check, _device, widget.system);
    } on PlatformException catch (e) {
      return Result.refused(e);
    }
  }

  /// Null when the user went back.
  Future<Result?> _open(Check check) =>
      Navigator.of(context).push<Result>(MaterialPageRoute(builder: (_) => _page(check)));

  Widget _page(Check check) => switch (check) {
    Check.touch => TouchPage(device: _device),
    Check.fingers => const FingersPage(),
    Check.display => DisplayPage(device: _device),
    Check.buttons => ButtonsPage(device: _device),
    Check.earpiece => CountPage(check: check, signal: _beep),
    Check.microphone => MicrophonePage(device: _device, system: widget.system),
    Check.light => LightPage(device: _device),
    Check.flash => CountPage(check: check, signal: _flash),
    Check.fingerprint => FingerprintPage(device: _device),
    Check.charging => ChargingPage(device: _device),
    _ => CameraPage(device: _device, system: widget.system, front: check == Check.frontCamera),
  };

  Future<void> _beep(int times) => _device.play(
    tones([
      for (var i = 0; i < times; i++) ...[(880, 880), (0, 0)],
    ], const Duration(milliseconds: 250)),
    earpiece: true,
  );

  Future<void> _flash(int times) async {
    for (var i = 0; i < times; i++) {
      await _device.setTorch(on: true);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await _device.setTorch(on: false);
      await Future<void>.delayed(const Duration(milliseconds: 400));
    }
  }

  Future<void> _share() async {
    final phone = await _device.info();
    final now = DateTime.now();
    final file = File('${phone.cache}/diagnostics-${now.toIso8601String().substring(0, 10)}.txt')
      ..writeAsStringSync(report(_results, phone, now));
    await widget.system.shareFiles([file.path], mime: 'text/plain');
  }

  Future<void> _clear() async {
    final sure = await confirmDestructive(
      context,
      title: 'Clear all results?',
      message: 'Every check goes back to untested.',
      confirmLabel: 'Clear',
    );
    if (sure) _results.clear();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _results,
    builder: (context, _) => Scaffold(
      appBar: AppBar(
        title: const Text('Diagnostics'),
        actions: [
          if (!_results.isEmpty) ...[
            IconButton(tooltip: 'Share report', icon: const Icon(Icons.share), onPressed: _share),
            IconButton(tooltip: 'Clear results', icon: const Icon(Icons.delete_outline), onPressed: _clear),
          ],
          const AboutButton(appName: 'Diagnostics'),
        ],
      ),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: _current == null ? _start() : _progress(_current!),
          ),
          for (final handsOn in [false, true]) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.md, AppSpacing.md, 0),
              child: SectionHeader(handsOn ? 'With your help' : 'By itself'),
            ),
            for (final check in Check.values)
              if (check.handsOn == handsOn) _row(context, check),
          ],
        ],
      ),
    ),
  );

  Widget _start() {
    final left = _results.left;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        Text(
          _results.isEmpty
              ? 'Lay the phone on a table and start. The first checks run by themselves.'
              : [
                  for (final outcome in Outcome.values)
                    if (_results.count(outcome) case final count when count > 0)
                      '$count ${outcome.label.toLowerCase()}',
                ].join(', '),
        ),
        if (!_results.isEmpty && left.isNotEmpty)
          FilledButton(onPressed: () => _run(left), child: Text('Test what is left (${left.length})')),
        if (_results.isEmpty)
          FilledButton(onPressed: () => _run(Check.values), child: const Text('Test everything'))
        else
          FilledButton.tonal(onPressed: () => _run(Check.values), child: const Text('Test everything again')),
      ],
    );
  }

  Widget _progress(Check check) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppSpacing.sm,
    children: [
      Text('Testing: ${check.title}. Let the phone lie still.'),
      FilledButton.tonal(onPressed: () => _stopping = true, child: const Text('Stop')),
    ],
  );

  Widget _row(BuildContext context, Check check) {
    final Result(:outcome, :note) = _results[check];
    final colors = context.statusColors;
    return ListTile(
      leading: Icon(check.icon),
      title: Text(check.title),
      subtitle: note.isEmpty ? null : Text(note),
      trailing: check == _current
          ? const SizedBox.square(dimension: AppSpacing.lg, child: CircularProgressIndicator(strokeWidth: 2))
          : Icon(
              outcome.icon,
              semanticLabel: outcome.label,
              color: switch (outcome) {
                Outcome.passed => colors.success,
                Outcome.failed => colors.danger,
                _ => Theme.of(context).disabledColor,
              },
            ),
      onTap: _current == null ? () => _run([check]) : null,
    );
  }
}
