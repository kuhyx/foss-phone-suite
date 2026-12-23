import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

/// Stands in for Android's player: every file is a 65 s portrait video.
class FakeVideos extends VideoPlayerPlatform {
  final sources = <DataSource>[];

  /// Every call, in order. The player itself pauses once when it opens.
  final calls = <String>[];

  /// Files cannot be opened.
  bool broken = false;
  final _events = <int, StreamController<VideoEvent>>{};
  Duration position = Duration.zero;

  /// Players still holding a decoder.
  Iterable<int> get open => _events.keys;

  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    sources.add(options.dataSource);
    final id = sources.length;
    // The player waits for this cancel. Without the callback the answer comes
    // from outside the test's fake time and never arrives.
    final events = _events[id] = StreamController(onCancel: () async {});
    if (broken) {
      events.addError(PlatformException(code: 'gone', message: 'gone'));
    } else {
      events.add(
        VideoEvent(
          eventType: VideoEventType.initialized,
          duration: const Duration(seconds: 65),
          size: const Size(1080, 1920),
        ),
      );
    }
    return id;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => _events[playerId]!.stream;

  @override
  Future<void> dispose(int playerId) async {
    _events.remove(playerId);
  }

  @override
  Future<void> play(int playerId) async => calls.add('play');

  @override
  Future<void> pause(int playerId) async => calls.add('pause');

  @override
  Future<void> seekTo(int playerId, Duration position) async {
    this.position = position;
    calls.add('seek ${position.inSeconds}');
  }

  @override
  Future<Duration> getPosition(int playerId) async => position;

  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<void> setVolume(int playerId, double volume) async {}

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}

  @override
  Widget buildViewWithOptions(VideoViewOptions options) =>
      const ColoredBox(color: Color(0xFF004400));
}
