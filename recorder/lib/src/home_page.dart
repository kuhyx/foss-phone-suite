import 'dart:async';
import 'dart:io';

import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:kuhy_recorder/src/player_panel.dart';
import 'package:kuhy_recorder/src/record_panel.dart';
import 'package:kuhy_recorder/src/recorder_channel.dart';
import 'package:kuhy_recorder/src/recorder_settings.dart';
import 'package:kuhy_recorder/src/recording.dart';
import 'package:kuhy_recorder/src/recording_tile.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:suite_kit/suite_kit.dart';

/// The recordings, with the recorder or the player under them.
class HomePage extends StatefulWidget {
  const new({
    required this.settings,
    this.channel = const RecorderChannel(),
    this.system = const SuiteSystem(),
    super.key,
  });

  final RecorderSettings settings;
  final RecorderChannel channel;
  final SuiteSystem system;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  /// Twenty seconds of loudness: more than the widest screen shows.
  static const _levelsKept = 200;

  late final AppLifecycleListener _lifecycle;
  late final StreamSubscription<RecordState> _recordStates;
  late final StreamSubscription<PlayState> _playStates;
  List<Recording>? _recordings;
  RecordState _record = const RecordState();
  PlayState _play = const PlayState();
  final List<double> _levels = [];
  String? _query;

  RecorderChannel get _channel => widget.channel;

  @override
  void initState() {
    super.initState();
    // Another app may have deleted or added a file meanwhile.
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(_reload()));
    _recordStates = _channel.recordStates.listen(_onRecord);
    _playStates = _channel.playStates.listen((state) => setState(() => _play = state));
    unawaited(_reload());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    unawaited(_recordStates.cancel());
    unawaited(_playStates.cancel());
    super.dispose();
  }

  Future<void> _reload() async {
    final recordings = await _channel.list();
    if (mounted) setState(() => _recordings = recordings);
  }

  void _onRecord(RecordState state) {
    setState(() {
      _record = state;
      if (state.phase == RecordPhase.idle) _levels.clear();
      if (state.phase == RecordPhase.recording) _levels.add(state.level);
      if (_levels.length > _levelsKept) _levels.removeAt(0);
    });
    if (state.error case final error?) showError(context, 'Not recorded: $error');
    if (state.saved case final saved?) {
      showToast(context, 'Saved as ${p.basenameWithoutExtension(saved)}');
      unawaited(_reload());
    }
  }

  Future<void> _start() async {
    const microphone = [SuitePermission.microphone];
    if (!await widget.system.has(microphone)) {
      // Notifications carry the Stop button outside the app; recording works without them.
      await widget.system.request([...microphone, SuitePermission.notifications]);
      if (!await widget.system.has(microphone)) {
        if (mounted) _offerSettings();
        return;
      }
    }
    await _channel.start(widget.settings.quality.bitRate);
  }

  void _offerSettings() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Recording needs the microphone permission'),
        action: SnackBarAction(label: 'Settings', onPressed: widget.system.openAppSettings),
      ),
    );
  }

  Future<void> _discard() async {
    final sure = await confirmDestructive(
      context,
      title: 'Discard this recording?',
      message: 'What was recorded so far is lost.',
      confirmLabel: 'Discard',
    );
    if (sure) await _channel.discard();
  }

  Future<void> _open(Recording recording) async {
    if (_record.phase != RecordPhase.idle) {
      showToast(context, 'Stop recording first');
      return;
    }
    try {
      await _channel.open(recording.path);
    } on PlatformException {
      if (mounted) showError(context, 'This recording cannot be played');
    }
  }

  Future<void> _act(Recording recording, RecordingAction action) => switch (action) {
    RecordingAction.share => widget.system.shareFiles([recording.path], mime: 'audio/mp4'),
    RecordingAction.rename => _rename(recording),
    RecordingAction.delete => _delete(recording),
  };

  Future<void> _rename(Recording recording) async {
    final name = await promptText(
      context,
      title: 'Rename',
      initial: recording.name,
      action: 'Rename',
      validate: (name) {
        if (name.isEmpty || name.startsWith('.')) return 'Type a name';
        if (name.contains(RegExp(r'[/\\:*?"<>|]'))) return r'A name cannot contain / \ : * ? " < > |';
        final taken = name != recording.name && File(recording.renamed(name)).existsSync();
        return taken ? 'This name is taken' : null;
      },
    );
    if (name == null || name == recording.name) return;
    await _change(recording, (file) => file.renameSync(recording.renamed(name)));
  }

  Future<void> _delete(Recording recording) async {
    final sure = await confirmDestructive(
      context,
      title: 'Delete ${recording.name}?',
      message: 'It cannot be brought back.',
    );
    if (sure) await _change(recording, (file) => file.deleteSync());
  }

  /// Runs [change] on the file, after the player let go of it.
  Future<void> _change(Recording recording, void Function(File file) change) async {
    if (_play.path == recording.path) await _channel.close();
    try {
      change(File(recording.path));
    } on FileSystemException catch (e) {
      if (mounted) showError(context, e.osError?.message ?? e.message);
    }
    await _reload();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.settings,
    builder: (context, _) => PopScope(
      canPop: _query == null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) setState(() => _query = null);
      },
      child: Scaffold(
        appBar: _query == null ? _titleBar() : _searchBar(),
        body: _list(),
        // Down here, messages show above the buttons instead of on them.
        bottomNavigationBar: _panel(),
      ),
    ),
  );

  AppBar _titleBar() => AppBar(
    title: const Text('Recorder'),
    actions: [
      IconButton(
        tooltip: 'Search',
        icon: const Icon(Icons.search),
        onPressed: () => setState(() => _query = ''),
      ),
      PopupMenuButton<RecordingOrder>(
        tooltip: 'Sort',
        icon: const Icon(Icons.sort),
        initialValue: widget.settings.order,
        onSelected: (order) => widget.settings.order = order,
        itemBuilder: (_) => [
          for (final order in RecordingOrder.values) PopupMenuItem(value: order, child: Text(order.label)),
        ],
      ),
      PopupMenuButton<Quality>(
        tooltip: 'Quality',
        icon: const Icon(Icons.tune),
        initialValue: widget.settings.quality,
        onSelected: (quality) => widget.settings.quality = quality,
        itemBuilder: (_) => [
          for (final quality in Quality.values)
            PopupMenuItem(value: quality, child: Text(quality.description)),
        ],
      ),
      const AboutButton(appName: 'Recorder'),
    ],
  );

  AppBar _searchBar() => AppBar(
    leading: BackButton(onPressed: () => setState(() => _query = null)),
    title: TextField(
      autofocus: true,
      decoration: const InputDecoration(hintText: 'Search recordings', border: InputBorder.none),
      onChanged: (query) => setState(() => _query = query),
    ),
  );

  Widget _list() {
    final all = _recordings;
    if (all == null) return const SizedBox.shrink();
    final shown = arrange(all, widget.settings.order, _query ?? '');
    if (shown.isEmpty) {
      return EmptyState(
        icon: Icons.mic_none,
        title: all.isEmpty ? 'No recordings yet' : 'Nothing found',
        message: all.isEmpty ? 'Press the red button to make one.' : 'No recording has this in its name.',
      );
    }
    return ListView.builder(
      itemCount: shown.length,
      itemBuilder: (_, index) {
        final recording = shown[index];
        return RecordingTile(
          key: ValueKey(recording.path),
          recording: recording,
          open: recording.path == _play.path,
          onTap: () => _open(recording),
          onAction: (action) => _act(recording, action),
        );
      },
    );
  }

  Widget _panel() {
    final recording = _record.phase != RecordPhase.idle;
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: SizedBox(
          width: double.infinity,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (recording)
                RecordPanel(
                  state: _record,
                  levels: _levels,
                  onPause: _channel.pause,
                  onResume: _channel.resume,
                  onStop: _channel.stop,
                  onDiscard: _discard,
                ),
              if (!recording && _play.path != null)
                PlayerPanel(
                  state: _play,
                  onPlay: _channel.play,
                  onPause: _channel.pausePlayer,
                  onSeek: _channel.seek,
                  onSpeed: _channel.setSpeed,
                  onClose: _channel.close,
                ),
              if (!recording)
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: IconButton.filled(
                    tooltip: 'Record',
                    iconSize: 48,
                    style: IconButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
                    icon: Icon(Icons.mic, color: Theme.of(context).colorScheme.onError),
                    onPressed: _start,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
