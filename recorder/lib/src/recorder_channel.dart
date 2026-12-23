import 'package:flutter/services.dart';
import 'package:kuhy_recorder/src/recording.dart';

enum RecordPhase { idle, recording, paused }

/// What the microphone is doing, ten times a second while it is on.
class RecordState {
  const new({
    this.phase = RecordPhase.idle,
    this.elapsed = Duration.zero,
    this.level = 0,
    this.saved,
    this.error,
  });

  factory of(Map<Object?, Object?> raw) => RecordState(
    phase: RecordPhase.values.byName(raw['phase']! as String),
    elapsed: Duration(milliseconds: raw['elapsedMs']! as int),
    level: raw['level']! as double,
    saved: raw['saved'] as String?,
    error: raw['error'] as String?,
  );

  final RecordPhase phase;
  final Duration elapsed;

  /// Loudness from 0 to 1.
  final double level;

  /// Path of the recording that was just finished.
  final String? saved;
  final String? error;
}

/// What the loudspeaker is doing. [path] is null while nothing is open.
class PlayState {
  const new({
    this.path,
    this.playing = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.speed = 1,
  });

  factory of(Map<Object?, Object?> raw) => PlayState(
    path: raw['path'] as String?,
    playing: raw['playing']! as bool,
    position: Duration(milliseconds: raw['positionMs']! as int),
    duration: Duration(milliseconds: raw['durationMs']! as int),
    speed: raw['speed']! as double,
  );

  final String? path;
  final bool playing;
  final Duration position;
  final Duration duration;
  final double speed;
}

/// The microphone service and the player on the Android side.
class RecorderChannel {
  const new();

  static const methods = MethodChannel('kuhy_recorder/recorder');
  static const recordEvents = EventChannel('kuhy_recorder/events');
  static const playEvents = EventChannel('kuhy_recorder/player');

  Stream<RecordState> get recordStates =>
      recordEvents.receiveBroadcastStream().map((raw) => RecordState.of(raw as Map<Object?, Object?>));

  Stream<PlayState> get playStates =>
      playEvents.receiveBroadcastStream().map((raw) => PlayState.of(raw as Map<Object?, Object?>));

  Future<void> start(int bitRate) => methods.invokeMethod<void>('start', {'bitRate': bitRate});
  Future<void> pause() => methods.invokeMethod<void>('pause');
  Future<void> resume() => methods.invokeMethod<void>('resume');
  Future<void> stop() => methods.invokeMethod<void>('stop');
  Future<void> discard() => methods.invokeMethod<void>('discard');

  Future<List<Recording>> list() async => [
    for (final raw
        in await methods.invokeListMethod<Map<Object?, Object?>>('list') ?? const <Map<Object?, Object?>>[])
      Recording.of(raw),
  ];

  Future<void> open(String path) => methods.invokeMethod<void>('open', {'path': path});
  Future<void> play() => methods.invokeMethod<void>('play');
  Future<void> pausePlayer() => methods.invokeMethod<void>('pausePlayer');
  Future<void> seek(Duration to) => methods.invokeMethod<void>('seek', {'positionMs': to.inMilliseconds});
  Future<void> setSpeed(double speed) => methods.invokeMethod<void>('speed', {'speed': speed});
  Future<void> close() => methods.invokeMethod<void>('close');
}
