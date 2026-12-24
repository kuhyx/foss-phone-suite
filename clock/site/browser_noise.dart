import 'dart:async';
import 'dart:js_interop';

import 'package:kuhy_clock/src/clock_channel.dart';
import 'package:kuhy_clock/src/site/site_clock.dart';
import 'package:kuhy_clock/src/site/tones.dart';
import 'package:web/web.dart' as web;

/// Rings through the page's loudspeaker, growing louder at first, and shows a notice when the page is hidden.
class BrowserNoise implements SiteNoise {
  new() {
    // A browser keeps a page silent until someone has touched it.
    void wake(web.Event _) => unawaited(_audio.resume().toDart);
    for (final event in ['pointerdown', 'keydown']) {
      web.window.addEventListener(event, wake.toJS, web.AddEventListenerOptions(capture: true));
    }
  }

  final _audio = web.AudioContext();
  web.AudioBufferSourceNode? _playing;
  web.Notification? _notice;
  Timer? _buzz;

  /// Must run while the user's tap is still being handled, or the browser ignores it.
  void askToNotify() {
    if (web.Notification.permission == 'default') web.Notification.requestPermission();
  }

  /// Lets the user hear [sound], once and at full volume.
  void sample(String sound) {
    stop();
    _play(sound, loop: false);
  }

  @override
  void start(Ring ring, String? sound, {required bool vibrate}) {
    stop();
    _play(sound, loop: true);
    if (vibrate) {
      void buzz() => web.window.navigator.vibrate(500.toJS);
      buzz();
      _buzz = Timer.periodic(const Duration(milliseconds: 1200), (_) => buzz());
    }
    if (web.document.hidden && web.Notification.permission == 'granted') _show(ring);
  }

  @override
  void stop() {
    _playing?.stop();
    _playing = null;
    _buzz?.cancel();
    _notice?.close();
    _notice = null;
  }

  void _play(String? sound, {required bool loop}) {
    final tone = Tone.of(sound);
    if (tone == null) return;
    final rate = _audio.sampleRate.round();
    final samples = tone.samples(rate);
    final buffer = _audio.createBuffer(1, samples.length, rate)..copyToChannel(samples.toJS, 0);
    final volume = _audio.createGain()..connect(_audio.destination);
    volume.gain.setValueAtTime(loop ? 0.1 : 0.5, _audio.currentTime);
    if (loop) volume.gain.linearRampToValueAtTime(0.8, _audio.currentTime + 20);
    _playing = _audio.createBufferSource()
      ..buffer = buffer
      ..loop = loop
      ..connect(volume)
      ..start();
  }

  void _show(Ring ring) {
    final title = ring.isTimer ? 'Time is up' : 'Alarm';
    try {
      _notice = web.Notification(title, web.NotificationOptions(body: ring.label, requireInteraction: true))
        ..onclick = ((web.Event _) => web.window.focus()).toJS;
    } on Object {
      // Chrome on Android lets only a service worker show notices; the sound has to do.
    }
  }
}

/// Runs [tick] twice a second from a worker: a browser slows the timers of a hidden page down to one a minute.
void everyHalfSecond(void Function() tick) {
  final script = web.Blob(
    ['setInterval(() => postMessage(0), 500)'.toJS].toJS,
    web.BlobPropertyBag(type: 'text/javascript'),
  );
  web.Worker(web.URL.createObjectURL(script).toJS).onmessage = ((web.Event _) => tick()).toJS;
}
