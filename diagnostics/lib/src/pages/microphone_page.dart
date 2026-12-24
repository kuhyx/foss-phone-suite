import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:kuhy_diagnostics/src/check.dart';
import 'package:kuhy_diagnostics/src/device.dart';
import 'package:kuhy_diagnostics/src/pages/check_page.dart';
import 'package:kuhy_diagnostics/src/sound.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_kit/suite_kit.dart';

/// Records a few words, measures both microphones and plays the words back.
class MicrophonePage extends StatefulWidget {
  const new({required this.device, required this.system, super.key});

  final Device device;
  final SuiteSystem system;

  @override
  State<MicrophonePage> createState() => _MicrophonePageState();
}

class _MicrophonePageState extends State<MicrophonePage> {
  /// Quieter than this next to a talking mouth means a dead or blocked microphone, in dB.
  static const _dead = -65.0;

  /// What the phone does now; null while it waits for a button.
  String? _busy;
  bool _played = false;

  Future<void> _start() async {
    if (!await widget.system.request([SuitePermission.microphone])) {
      if (mounted) context.leave(const Result.untested('Needs the microphone permission'));
      return;
    }
    try {
      setState(() => _busy = 'Speak now');
      final sound = await widget.device.record(const Duration(seconds: 3));
      if (!mounted) return;
      final (first, second) = loudness(sound);
      if (first < _dead || second < _dead) {
        final which = first < _dead && second < _dead
            ? 'Both microphones record'
            : 'One of the two microphones records';
        context.leave(Result.failed('$which only silence'));
        return;
      }
      setState(() => _busy = 'Listen');
      await widget.device.play(sound);
    } on PlatformException catch (e) {
      if (mounted) context.leave(Result.refused(e));
    }
    if (mounted) {
      setState(() {
        _busy = null;
        _played = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) => CheckPage(
    check: Check.microphone,
    body: Center(child: Text(_busy ?? '', style: Theme.of(context).textTheme.displaySmall)),
    actions: [
      if (_busy == null) ...[
        if (_played) const Verdict(question: 'Did you hear yourself clearly?', failed: 'Not heard clearly'),
        const SizedBox(height: AppSpacing.sm),
        if (_played)
          OutlinedButton(onPressed: _start, child: const Text('Again'))
        else
          FilledButton(onPressed: _start, child: const Text('Start')),
      ],
    ],
  );
}
