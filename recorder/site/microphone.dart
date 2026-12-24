import 'dart:async';
import 'dart:js_interop';
import 'dart:math';

import 'package:kuhy_recorder/src/site/site_folder.dart';
import 'package:web/web.dart' as web;

/// The microphone, in the place of `RecordingService.kt`.
class Microphone {
  new(this._folder, this._send) {
    // Leaving would lose what was said so far.
    void ask(web.Event event) => _phase == 'idle' ? null : event.preventDefault();
    web.window.addEventListener('beforeunload', ask.toJS);
  }

  /// Best first. Every player knows the first two; Firefox writes only the last one.
  static const _formats = [
    'audio/mp4;codecs=mp4a.40.2',
    'audio/mp4;codecs=opus',
    'audio/webm;codecs=opus',
    'audio/ogg;codecs=opus',
  ];

  final SiteFolder<web.Blob> _folder;
  final void Function(Object? state) _send;
  final _watch = Stopwatch();
  var _phase = 'idle';
  var _wanted = true;
  web.MediaRecorder? _recorder;
  web.AudioContext? _audio;
  web.AnalyserNode? _meter;
  Timer? _tick;

  Map<String, Object?> state({String? saved, String? error}) => {
    'phase': _phase,
    'elapsedMs': _phase == 'idle' ? 0 : _watch.elapsedMilliseconds,
    'level': _phase == 'recording' ? _level() : 0.0,
    'saved': saved,
    'error': error,
  };

  Future<void> start(int bitRate) async {
    if (_phase != 'idle') return;
    try {
      final wanted = web.MediaStreamConstraints(audio: true.toJS);
      final sound = await web.window.navigator.mediaDevices.getUserMedia(wanted).toDart;
      // A second tap, while the browser was still asking.
      if (_phase != 'idle') return _release(sound);
      bool writes(String format) => web.MediaRecorder.isTypeSupported(format);
      final format = _formats.where(writes).firstOrNull ?? '';
      final options = web.MediaRecorderOptions(mimeType: format, audioBitsPerSecond: bitRate);
      final parts = <web.Blob>[];
      _recorder = web.MediaRecorder(sound, options)
        ..ondataavailable = ((web.BlobEvent event) => parts.add(event.data)).toJS
        // Also comes when the microphone is unplugged; that keeps the recording.
        ..onstop = ((web.Event _) => unawaited(_finish(sound, parts))).toJS
        ..start();
      _audio = web.AudioContext();
      _meter = _audio!.createAnalyser()..fftSize = 8192;
      _audio!.createMediaStreamSource(sound).connect(_meter!);
    } on Object catch (error) {
      _send(state(error: _reason(error)));
      return;
    }
    _wanted = true;
    _watch
      ..reset()
      ..start();
    _go('recording');
    // Asks the browser not to throw the recordings away when the disk gets full.
    unawaited(web.window.navigator.storage.persist().toDart);
  }

  void pause() {
    if (_phase != 'recording') return;
    _recorder!.pause();
    _watch.stop();
    _go('paused');
  }

  void resume() {
    if (_phase != 'paused') return;
    _recorder!.resume();
    _watch.start();
    _go('recording');
  }

  void stop({required bool keep}) {
    if (_phase == 'idle') return;
    _wanted = keep;
    _recorder!.stop();
  }

  void _go(String phase) {
    _phase = phase;
    _tick?.cancel();
    _tick = phase == 'recording'
        ? Timer.periodic(const Duration(milliseconds: 100), (_) => _send(state()))
        : null;
    _send(state());
  }

  Future<void> _finish(web.MediaStream stream, List<web.Blob> parts) async {
    final duration = _watch.elapsed;
    _watch.stop();
    _release(stream);
    unawaited(_audio!.close().toDart);
    _tick?.cancel();
    _phase = 'idle';
    if (!_wanted) return _send(state());
    final sound = web.Blob(parts.toJS, web.BlobPropertyBag(type: _recorder!.mimeType.split(';').first));
    try {
      final path = await _folder.add(
        SiteSound(sound: sound, size: sound.size, duration: duration, modified: DateTime.now()),
      );
      _send(state(saved: path));
    } on Object catch (error) {
      _send(state(error: _reason(error)));
    }
  }

  void _release(web.MediaStream stream) {
    for (final track in stream.getTracks().toDart) {
      track.stop();
    }
  }

  String _reason(Object error) =>
      '$error'.replaceFirst(RegExp(r'^\w+: '), '').replaceFirst(RegExp(r'\.$'), '');

  double _level() {
    final samples = JSFloat32Array.withLength(_meter!.fftSize);
    _meter!.getFloatTimeDomainData(samples);
    return samples.toDart.fold<double>(0, (loudest, sample) => max(loudest, sample.abs())).clamp(0, 1);
  }
}
