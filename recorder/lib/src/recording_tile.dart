import 'package:kuhy_recorder/src/recording.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_kit/suite_kit.dart';

enum RecordingAction {
  share('Share'),
  rename('Rename'),
  delete('Delete');

  new(this.label);

  final String label;
}

/// One recording in the list.
class RecordingTile extends StatelessWidget {
  const new({
    required this.recording,
    required this.open,
    required this.onTap,
    required this.onAction,
    super.key,
  });

  final Recording recording;

  /// Whether this is the one in the player.
  final bool open;
  final VoidCallback onTap;
  final ValueChanged<RecordingAction> onAction;

  @override
  Widget build(BuildContext context) => ListTile(
    selected: open,
    leading: Icon(open ? Icons.graphic_eq : Icons.play_arrow),
    title: Text(recording.name),
    subtitle: Text(
      '${formatDuration(recording.duration)} · ${formatDayTime(recording.modified, now: DateTime.now())}'
      ' · ${formatBytes(recording.size)}',
    ),
    trailing: PopupMenuButton<RecordingAction>(
      tooltip: 'Actions for ${recording.name}',
      onSelected: onAction,
      itemBuilder: (_) => [
        for (final action in RecordingAction.values) PopupMenuItem(value: action, child: Text(action.label)),
      ],
    ),
    onTap: onTap,
  );
}
