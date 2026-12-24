import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/services.dart';
import 'package:kuhy_recorder/src/site/site_folder.dart';
import 'package:web/web.dart' as web;

/// Plays one recording at a time, in the place of `Player.kt`.
class Loudspeaker {
  new(this._send) {
    _audio
      ..onended = ((web.Event _) => _seekTo(0)).toJS
      ..onplay = ((web.Event _) => _report()).toJS
      ..onpause = ((web.Event _) => _report()).toJS;
  }

  final void Function(Object? state) _send;
  final _audio = web.HTMLAudioElement();
  String? _path;
  Duration _duration = Duration.zero;
  double _speed = 1;
  Timer? _tick;

  Map<String, Object?> get state => {
    'path': _path,
    'playing': _playing,
    'positionMs': _path == null ? 0 : (_audio.currentTime * 1000).round().clamp(0, _duration.inMilliseconds),
    'durationMs': _duration.inMilliseconds,
    'speed': _speed,
  };

  bool get _playing => _path != null && !_audio.paused && !_audio.ended;

  Future<void> open(String path, SiteSound<web.Blob>? sound) async {
    close();
    try {
      if (sound == null) throw const FormatException('This recording is gone');
      _audio.src = web.URL.createObjectURL(sound.sound);
      await _until('loadedmetadata');
      // A browser writes no length into its recordings, and cannot jump in them until it has looked for the end.
      if (!_audio.duration.isFinite) {
        _audio.currentTime = 1e9;
        await _until('seeked');
        _audio.currentTime = 0;
      }
    } on Object catch (error) {
      _forget();
      throw PlatformException(code: 'io', message: '$error');
    }
    _path = path;
    _duration = sound.duration;
    await play();
  }

  Future<void> play() async {
    if (_path == null) return;
    _audio.playbackRate = _speed;
    await _audio.play().toDart;
  }

  void pause() => _audio.pause();

  void seek(int positionMs) => _seekTo(positionMs / 1000);

  void setSpeed(double speed) {
    _speed = speed;
    _audio.playbackRate = speed;
    _report();
  }

  void close() {
    _audio.pause();
    _forget();
    _path = null;
    _duration = Duration.zero;
    _report();
  }

  void _seekTo(double seconds) {
    _audio.currentTime = seconds;
    _report();
  }

  void _forget() {
    if (_audio.src.isEmpty) return;
    web.URL.revokeObjectURL(_audio.src);
    _audio
      ..removeAttribute('src')
      ..load();
  }

  /// Now, and ten times a second while it plays.
  void _report() {
    _send(state);
    _tick?.cancel();
    _tick = _playing ? Timer.periodic(const Duration(milliseconds: 100), (_) => _send(state)) : null;
  }

  Future<void> _until(String event) {
    final done = Completer<void>();
    final once = web.AddEventListenerOptions(once: true);
    void failed(web.Event _) =>
        done.isCompleted ? null : done.completeError(FormatException(_audio.error?.message ?? 'Unreadable'));
    void ready(web.Event _) => done.isCompleted ? null : done.complete();
    _audio
      ..addEventListener(event, ready.toJS, once)
      ..addEventListener('error', failed.toJS, once);
    return done.future;
  }
}
