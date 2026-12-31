import 'package:design_system/design_system.dart';
import 'package:kuhy_clock/src/access.dart';
import 'package:kuhy_clock/src/clock_channel.dart';
import 'package:kuhy_clock/src/countdown.dart';
import 'package:kuhy_clock/src/ticking.dart';
import 'package:kuhy_clock/src/timer_keypad.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_kit/suite_kit.dart';

/// The timers, or the keypad to set the first one.
class TimersPage extends StatelessWidget {
  const new({required this.timers, required this.channel, required this.access, super.key});

  final List<Countdown> timers;
  final ClockChannel channel;
  final Access access;

  Future<void> _start(Duration length, String label) async {
    await access.ask();
    await channel.startTimer(length, label);
  }

  void _add(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (context) => AppPage(
        name: 'Timer',
        body: TimerKeypad(
          onStart: (length, label) {
            Navigator.of(context).pop();
            return _start(length, label);
          },
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => AppPage(
    name: 'Timers',
    // The keypad does not scroll past a corner button, so About is beside its Start.
    actions: timers.isEmpty ? const [] : const [AboutButton(appName: 'Clock')],
    floatingActionButton: timers.isEmpty
        ? null
        : FloatingActionButton(tooltip: 'Add', onPressed: () => _add(context), child: const Icon(Icons.add)),
    body: timers.isEmpty
        ? TimerKeypad(
            onStart: _start,
            trailing: const AboutButton(appName: 'Clock'),
          )
        : Ticking(
            // Often enough that no second is seen to be skipped.
            every: timers.any((timer) => timer.running) ? const Duration(milliseconds: 200) : null,
            builder: (context, now) => ListView(
              padding: AppPage.room + const EdgeInsets.only(bottom: kMinInteractiveDimension + AppSpacing.sm),
              children: [
                AccessCard(access: access),
                for (final timer in timers) _card(context, timer, timer.leftAt(now)),
              ],
            ),
          ),
  );

  Widget _card(BuildContext context, Countdown timer, Duration left) {
    final text = Theme.of(context).textTheme;
    final length = lengthText(timer.length);
    final name = timer.label.isEmpty ? length : timer.label;
    return AppCard(
      key: ValueKey(timer.id),
      margin: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.md, AppSpacing.md, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(timer.label.isEmpty ? length : '$name · $length')),
              IconButton(
                tooltip: 'Delete $name',
                icon: const Icon(Icons.close),
                onPressed: () => channel.deleteTimer(timer.id),
              ),
            ],
          ),
          Text(timer.done ? 'Done' : formatDuration(wholeSeconds(left)), style: text.displayMedium),
          const SizedBox(height: AppSpacing.sm),
          LinearProgressIndicator(
            // One that was given more time than its length starts from a full bar.
            value: (left.inMilliseconds / timer.length.inMilliseconds).clamp(0, 1),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              if (timer.running)
                FilledButton(onPressed: () => channel.pauseTimer(timer.id), child: const Text('Pause'))
              else
                FilledButton(
                  onPressed: () => channel.resumeTimer(timer.id),
                  child: Text(timer.done || timer.fresh ? 'Start' : 'Resume'),
                ),
              OutlinedButton(onPressed: () => channel.extendTimer(timer.id), child: const Text('+1 min')),
              if (!timer.fresh)
                OutlinedButton(onPressed: () => channel.resetTimer(timer.id), child: const Text('Reset')),
            ],
          ),
        ],
      ),
    );
  }
}
