import 'dart:math';
import 'dart:typed_data';

/// Every sound is 16-bit stereo at this many frames a second.
const sampleRate = 48000;

/// Loudness of a microphone that records nothing at all, in dB under full scale.
const double silence = -99;

/// Half of full scale: loud enough to hear, far from distortion.
const _amplitude = 16000;

/// Fades keep the speaker from clicking at both ends of a tone.
const int _fade = sampleRate ~/ 200;

/// One step after another, each with a pitch for the left and the right side; 0 is silence.
Int16List tones(List<(double, double)> steps, Duration each) {
  final frames = sampleRate * each.inMilliseconds ~/ 1000;
  final sound = Int16List(2 * frames * steps.length);
  var at = 0;
  for (final (left, right) in steps) {
    for (var i = 0; i < frames; i++) {
      final volume = _amplitude * min(1, min(i, frames - i) / _fade);
      sound[at++] = (volume * sin(2 * pi * left * i / sampleRate)).round();
      sound[at++] = (volume * sin(2 * pi * right * i / sampleRate)).round();
    }
  }
  return sound;
}

/// How long [hz] was the main thing either microphone heard in [recording].
Duration heard(Int16List recording, double hz) {
  const window = sampleRate ~/ 20;
  var count = 0;
  for (var start = 0; start + 2 * window <= recording.length; start += 2 * window) {
    final share = max(_share(recording, start, window, hz), _share(recording, start + 1, window, hz));
    if (share > 0.3) count++;
  }
  return const Duration(milliseconds: 50) * count;
}

/// How much of the sound in one window is the pitch [hz]: 1 is a pure tone.
double _share(Int16List recording, int start, int frames, double hz) {
  var re = 0.0;
  var im = 0.0;
  var energy = 0.0;
  for (var i = 0; i < frames; i++) {
    final value = recording[start + 2 * i];
    final angle = 2 * pi * hz * i / sampleRate;
    re += value * cos(angle);
    im += value * sin(angle);
    energy += value * value;
  }
  return energy == 0 ? 0 : 2 * (re * re + im * im) / (frames * energy);
}

/// Average loudness of the two microphones in dB under full scale.
(double, double) loudness(Int16List recording) => (_loudness(recording, 0), _loudness(recording, 1));

double _loudness(Int16List recording, int side) {
  var energy = 0.0;
  for (var i = side; i < recording.length; i += 2) {
    energy += recording[i] * recording[i];
  }
  if (energy == 0) return silence;
  return 20 * log(sqrt(energy / (recording.length / 2)) / 32768) / ln10;
}
