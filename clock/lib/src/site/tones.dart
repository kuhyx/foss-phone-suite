import 'dart:math';
import 'dart:typed_data';

import 'package:kuhy_clock/src/alarm.dart';

/// A sound the browser version makes itself, as it has no phone to borrow one from.
enum Tone {
  beeps('Beeps', [(0, 880), (0.2, 880), (0.4, 880), (0.6, 880)], 0.12, 1.4),
  bell('Bell', [(0, 660), (0.02, 1320), (0.04, 1982)], 1.8, 2),
  rising('Rising', [(0, 523.25), (0.25, 659.26), (0.5, 783.99), (0.75, 1046.5)], 0.5, 1.8);

  new(this.label, this.notes, this.ring, this.seconds);

  /// The one called [sound]; null when it is silent, and [beeps] when it is not known.
  static Tone? of(String? sound) => sound == Alarm.silent ? null : values.asNameMap()[sound] ?? beeps;

  final String label;

  /// When each note starts, in seconds, and its pitch in hertz.
  final List<(double, double)> notes;

  /// How long a note sounds, in seconds.
  final double ring;

  /// After this many seconds it starts again.
  final double seconds;

  /// One round of it at [rate] samples a second, from -1 to 1.
  Float32List samples(int rate) {
    final all = Float32List((seconds * rate).round());
    for (final (start, pitch) in notes) {
      final first = (start * rate).round();
      final length = (ring * rate).round();
      for (var i = 0; i < length && first + i < all.length; i++) {
        final t = i / rate;
        // Soft at both ends: a tone cut off in mid-swing clicks.
        final loudness = min(t / 0.005, 1) * pow(1 - i / length, this == beeps ? 0.2 : 2);
        all[first + i] += loudness * sin(2 * pi * pitch * t) / (this == beeps ? 1 : notes.length);
      }
    }
    return all;
  }
}
