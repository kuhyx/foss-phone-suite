import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kuhy_diagnostics/src/sound.dart';

void main() {
  const each = Duration(milliseconds: 400);

  test('a tone is heard at its own pitch, for as long as it sounds', () {
    final sound = tones([(1000, 0), (0, 1500)], each);
    expect(sound, hasLength(2 * 2 * 19200));
    expect(heard(sound, 1000), each);
    expect(heard(sound, 1500), each);
    expect(heard(sound, 700), Duration.zero);
  });

  test('silence holds no tone', () {
    expect(heard(Int16List(19200), 1000), Duration.zero);
  });

  test('loudness is told apart for the two microphones', () {
    final (left, right) = loudness(tones([(440, 0)], each));
    expect(left, closeTo(-9, 0.5));
    expect(right, silence);
    expect(loudness(Int16List(0)), (silence, silence));
  });
}
