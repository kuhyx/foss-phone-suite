import 'package:design_system/design_system.dart';
import 'package:kuhy_recorder/src/level_meter.dart';
import 'package:kuhy_recorder/src/recorder_channel.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_kit/suite_kit.dart';

/// Time, loudness and the buttons of a running recording.
class RecordPanel extends StatelessWidget {
  const new({
    required this.state,
    required this.levels,
    required this.onPause,
    required this.onResume,
    required this.onStop,
    required this.onDiscard,
    super.key,
  });

  final RecordState state;
  final List<double> levels;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onStop;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final running = state.phase == RecordPhase.recording;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(formatDuration(state.elapsed), style: Theme.of(context).textTheme.displaySmall),
          Text(running ? 'Recording' : 'Paused'),
          const SizedBox(height: AppSpacing.sm),
          LevelMeter(levels: levels),
          const SizedBox(height: AppSpacing.sm),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              IconButton(
                tooltip: 'Discard',
                iconSize: 32,
                icon: const Icon(Icons.delete_outline),
                onPressed: onDiscard,
              ),
              IconButton.filled(
                tooltip: 'Stop and save',
                iconSize: 48,
                icon: const Icon(Icons.stop),
                onPressed: onStop,
              ),
              if (running)
                IconButton(
                  tooltip: 'Pause recording',
                  iconSize: 32,
                  icon: const Icon(Icons.pause),
                  onPressed: onPause,
                )
              else
                IconButton(
                  tooltip: 'Resume recording',
                  iconSize: 32,
                  icon: const Icon(Icons.fiber_manual_record),
                  onPressed: onResume,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
