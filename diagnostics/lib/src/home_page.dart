import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:kuhy_diagnostics/src/automatic.dart';
import 'package:kuhy_diagnostics/src/check.dart';
import 'package:kuhy_diagnostics/src/check_list.dart';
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
import 'package:kuhy_diagnostics/src/plan.dart';
import 'package:kuhy_diagnostics/src/record.dart';
import 'package:kuhy_diagnostics/src/report.dart';
import 'package:kuhy_diagnostics/src/results.dart';
import 'package:kuhy_diagnostics/src/sound.dart';
import 'package:kuhy_diagnostics/src/summary.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_kit/suite_kit.dart';

/// Every check with how it ended, and the buttons that run them.
class HomePage extends StatefulWidget {
  const new({required this.results, required this.plan, this.system = const SuiteSystem(), super.key});

  final Results results;
  final Plan plan;
  final SuiteSystem system;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  /// A lower window, as in a split screen, scrolls: the rows would get too thin to hit.
  static const _leastHeight = 480.0;

  /// The check that runs now.
  Check? _current;

  /// Set by the Stop button; the running check ends first.
  bool _stopping = false;

  Results get _results => widget.results;
  Plan get _plan => widget.plan;
  late final Device _device = Device(
    onMeasured: (what, value) => _measured.putIfAbsent(what, () => []).add(value),
  );

  /// What the phone answered during the check that runs.
  Map<String, List<Object?>> _measured = {};

  /// Runs [checks] and tells what came out, as often as the user asks for it.
  Future<void> _start(List<Check> checks) async {
    var next = checks;
    while (next.isNotEmpty) {
      final told = await _run(next);
      if (!mounted || told.isEmpty) return;
      next = await showResults(context, told, _results) ? told : [];
    }
  }

  /// Returns the checks the user should hear about: a single one if it has something to
  /// say, of several only those that failed.
  Future<List<Check>> _run(List<Check> checks) async {
    _stopping = false;
    final told = <Check>[];
    final findings = <Finding>[];
    for (final check in checks) {
      setState(() => _current = check);
      _measured = {};
      final result = check.handsOn ? await _open(check) : await _automatic(check);
      if (!mounted) return [];
      if (result == null) break;
      _results[check] = result;
      findings.add((check: check, result: result, measured: _measured));
      if (checks.length == 1
          ? result != Result.skipped && result.note.isNotEmpty
          : result.outcome == Outcome.failed) {
        told.add(check);
      }
      if (_stopping) break;
    }
    setState(() => _current = null);
    writeRecord(await _device.info(), DateTime.now(), findings);
    return mounted ? told : [];
  }

  Future<void> _tell(List<Check> checks) async {
    if (await showResults(context, checks, _results)) await _start(checks);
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
    listenable: Listenable.merge([_results, _plan]),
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
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            child: SizedBox(
              height: max(box.maxHeight, _leastHeight),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _padded(Summary(results: _results, current: _current, onWhy: _tell)),
                  _choice('Include loud tests', _plan.loud, (include) => _plan.loud = include),
                  _choice(
                    'Include tests that need your help',
                    _plan.handsOn,
                    (include) => _plan.handsOn = include,
                  ),
                  _padded(Row(spacing: AppSpacing.sm, children: _buttons())),
                  const SizedBox(height: AppSpacing.md),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                      child: CheckList(
                        results: _results,
                        plan: _plan,
                        current: _current,
                        onTap: (check) =>
                            _results[check].outcome == Outcome.untested ? _start([check]) : _tell([check]),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _padded(Widget child) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
    child: child,
  );

  Widget _choice(String title, bool value, ValueChanged<bool> onChanged) => CheckboxListTile(
    title: Text(title),
    value: value,
    onChanged: _current == null ? (include) => onChanged(include!) : null,
    controlAffinity: ListTileControlAffinity.leading,
    contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
    horizontalTitleGap: AppSpacing.sm,
    visualDensity: const VisualDensity(vertical: VisualDensity.minimumDensity),
  );

  /// Side by side, so the list below stays where it is.
  List<Widget> _buttons() {
    if (_current != null) {
      return [
        Expanded(
          child: FilledButton.tonal(onPressed: () => _stopping = true, child: const Text('Stop')),
        ),
      ];
    }
    final all = Check.values.where(_plan.includes).toList();
    final left = _results.left.where(_plan.includes).toList();
    return [
      if (left.isNotEmpty)
        Expanded(
          child: FilledButton(
            onPressed: () => _start(left),
            child: _line(
              left.length == all.length ? 'Start ${all.length} tests' : 'Test the rest (${left.length})',
            ),
          ),
        ),
      if (left.length < all.length)
        Expanded(
          child: FilledButton.tonal(onPressed: () => _start(all), child: _line('Test again (${all.length})')),
        ),
    ];
  }

  /// A second line would take its height from the list.
  Widget _line(String text) => FittedBox(fit: BoxFit.scaleDown, child: Text(text));
}
