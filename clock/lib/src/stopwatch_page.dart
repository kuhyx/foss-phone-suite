import 'package:design_system/design_system.dart';
import 'package:kuhy_clock/src/stopwatch.dart';
import 'package:kuhy_clock/src/ticking.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_kit/suite_kit.dart';

class StopwatchPage extends StatelessWidget {
  const new({required this.model, super.key});

  final StopwatchModel model;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final running = model.running;
      final started = running || model.elapsed > Duration.zero;
      final laps = lapsOf(model.totals);
      return Scaffold(
        appBar: AppBar(
          title: const Text('Stopwatch'),
          actions: const [AboutButton(appName: 'Clock')],
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Ticking(
                every: running ? const Duration(milliseconds: 33) : null,
                builder: (context, _) => FittedBox(
                  child: Text(
                    formatStopwatch(model.elapsed),
                    // Digits of one width, or the whole number shivers.
                    style: Theme.of(context).textTheme.displayLarge
                        ?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                  ),
                ),
              ),
            ),
            Expanded(child: ListView(children: [for (final lap in laps) _lap(context, lap, laps)])),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                      onPressed: started ? (running ? model.lap : model.reset) : null,
                      child: Text(running ? 'Lap' : 'Reset'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                      onPressed: running ? model.pause : model.start,
                      child: Text(running ? 'Pause' : (started ? 'Resume' : 'Start')),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );

  /// Marks the fastest and slowest once there are enough laps for that to say something.
  Widget _lap(BuildContext context, Lap lap, List<Lap> all) {
    final times = [for (final one in all) one.time]..sort();
    final mark = switch (lap.time) {
      _ when all.length < 3 => null,
      final time when time == times.first => 'fastest',
      final time when time == times.last => 'slowest',
      _ => null,
    };
    return ListTile(
      leading: Text('${lap.number}'),
      title: Text(formatStopwatch(lap.time)),
      subtitle: mark == null ? null : Text(mark),
      trailing: Text(formatStopwatch(lap.total)),
    );
  }
}
