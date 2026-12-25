import 'package:design_system/design_system.dart';
import 'package:kuhy_recorder/src/recorder_channel.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:suite_kit/suite_kit.dart';

/// Seek bar, skips and speed for the recording being played.
class PlayerPanel extends StatefulWidget {
  const new({
    required this.state,
    required this.onPlay,
    required this.onPause,
    required this.onSeek,
    required this.onSpeed,
    required this.onClose,
    super.key,
  });

  static const speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];

  final PlayState state;
  final VoidCallback onPlay;
  final VoidCallback onPause;
  final ValueChanged<Duration> onSeek;
  final ValueChanged<double> onSpeed;
  final VoidCallback onClose;

  @override
  State<PlayerPanel> createState() => _PlayerPanelState();
}

class _PlayerPanelState extends State<PlayerPanel> {
  static const _skip = Duration(seconds: 10);

  /// Where the finger holds the slider; the player only follows once it lets go.
  double? _dragged;

  void _skipBy(Duration by) {
    final to = widget.state.position + by;
    final end = widget.state.duration;
    widget.onSeek(to.isNegative ? Duration.zero : (to > end ? end : to));
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final length = state.duration.inMilliseconds.toDouble();
    final value = (_dragged ?? state.position.inMilliseconds.toDouble()).clamp(0.0, length);
    final shown = Duration(milliseconds: value.round());
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.sm),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  p.basenameWithoutExtension(state.path!),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(tooltip: 'Close player', icon: const Icon(Icons.close), onPressed: widget.onClose),
            ],
          ),
          Slider(
            value: value,
            max: length,
            label: formatDuration(shown),
            semanticFormatterCallback: (ms) => formatDuration(Duration(milliseconds: ms.round())),
            onChanged: (ms) => setState(() => _dragged = ms),
            onChangeEnd: (ms) {
              _dragged = null;
              widget.onSeek(Duration(milliseconds: ms.round()));
            },
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [Text(formatDuration(shown)), Text(formatDuration(state.duration))],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              IconButton(
                tooltip: 'Back 10 seconds',
                icon: const Icon(Icons.replay_10),
                onPressed: () => _skipBy(-_skip),
              ),
              if (state.playing)
                IconButton.filled(tooltip: 'Pause', icon: const Icon(Icons.pause), onPressed: widget.onPause)
              else
                IconButton.filled(
                  tooltip: 'Play',
                  icon: const Icon(Icons.play_arrow),
                  onPressed: widget.onPlay,
                ),
              IconButton(
                tooltip: 'Forward 10 seconds',
                icon: const Icon(Icons.forward_10),
                onPressed: () => _skipBy(_skip),
              ),
              PopupMenuButton<double>(
                tooltip: 'Speed',
                initialValue: state.speed,
                onSelected: widget.onSpeed,
                itemBuilder: (_) => [
                  for (final speed in PlayerPanel.speeds)
                    PopupMenuItem(value: speed, child: Text(_speedText(speed))),
                ],
                // one-look: a finger needs 48 px to open the menu
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  child: Center(widthFactor: 1, heightFactor: 1, child: Text(_speedText(state.speed))),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// `1x`, `0.75x`.
String _speedText(double speed) => '${speed == speed.roundToDouble() ? speed.round() : speed}x';
