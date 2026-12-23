import 'package:design_system/design_system.dart';
import 'package:kuhy_clock/src/clock_channel.dart';
import 'package:kuhy_clock/src/ticking.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_kit/suite_kit.dart';

/// The whole app while it lies over the lock screen: what rings, and nothing else.
class RingScreen extends StatefulWidget {
  const new({this.channel = const ClockChannel(), super.key});

  final ClockChannel channel;

  @override
  State<RingScreen> createState() => _RingScreenState();
}

class _RingScreenState extends State<RingScreen> {
  late final Stream<ClockState> _states = widget.channel.states;

  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: _states,
    builder: (_, snapshot) => switch (snapshot.data?.ringing.firstOrNull) {
      null => const Scaffold(),
      final ring => RingPage(ring: ring, channel: widget.channel),
    },
  );
}

/// What is ringing, with one large button to stop it and one to put it off.
class RingPage extends StatelessWidget {
  const new({required this.ring, required this.channel, super.key});

  final Ring ring;
  final ClockChannel channel;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final button = FilledButton.styleFrom(minimumSize: const Size.fromHeight(72), textStyle: text.titleLarge);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            children: [
              const Spacer(),
              Icon(ring.isTimer ? Icons.hourglass_bottom : Icons.alarm, size: AppSpacing.xxl),
              const SizedBox(height: AppSpacing.md),
              Text(ring.isTimer ? 'Time is up' : 'Alarm', style: text.titleLarge),
              Ticking(
                builder: (_, now) => Text(
                  ring.isTimer ? '+${formatDuration(now.difference(ring.at))}' : formatTime(now),
                  style: text.displayLarge,
                ),
              ),
              Text(ring.label, style: text.titleMedium, textAlign: TextAlign.center, maxLines: 4),
              const Spacer(),
              FilledButton.tonal(
                style: button.copyWith(
                  foregroundColor: WidgetStatePropertyAll(Theme.of(context).colorScheme.onSurface),
                ),
                onPressed: channel.later,
                child: Text(ring.isTimer ? '+1 minute' : 'Snooze ${ring.snoozeMinutes} min'),
              ),
              const SizedBox(height: AppSpacing.md),
              FilledButton(style: button, onPressed: channel.stop, child: const Text('Stop')),
            ],
          ),
        ),
      ),
    );
  }
}
