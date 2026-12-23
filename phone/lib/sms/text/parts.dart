import 'package:flutter/widgets.dart';

const _signs = '@£\$¥\n\rΔ_ΦΓΛΩΠΨΣΘΞ !"#¤%&\'()*+,-./0123456789:;<=>?¡§¿';
const _letters =
    'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz'
    'èéùìòÇØøÅåÆæßÉÄÖÑÜäöñüà';
const _double = '\f^{}\\[~]|€';

/// How many messages [text] is sent as, and how many places are left in the
/// last one. One letter outside the GSM alphabet, such as "ą", makes every
/// place of the text cost more.
({int parts, int left, bool unicode}) countParts(String text) {
  final letters = text.split('');
  final unicode = !letters.every((c) => '$_signs$_letters$_double'.contains(c));
  return unicode
      ? _fill(_whole(text), alone: 70, joined: 67, unicode: true)
      : _fill(
          [
            for (final c in letters)
              if (_double.contains(c)) 2 else 1,
          ],
          alone: 160,
          joined: 153,
          unicode: false,
        );
}

/// The sizes of what must stay in one part: Android cuts between visible
/// characters, so a family emoji moves to the next part as a whole.
List<int> _whole(String text) => [
  for (final char in text.characters)
    if (char.length <= 67)
      char.length
    else
      for (final rune in char.runes)
        if (rune > 0xffff) 2 else 1,
];

({int parts, int left, bool unicode}) _fill(
  List<int> sizes, {
  required int alone,
  required int joined,
  required bool unicode,
}) {
  final total = sizes.fold(0, (sum, size) => sum + size);
  if (total <= alone) return (parts: 1, left: alone - total, unicode: unicode);
  var parts = 1;
  var left = joined;
  for (final size in sizes) {
    if (size > left) {
      parts++;
      left = joined;
    }
    left -= size;
  }
  return (parts: parts, left: left, unicode: unicode);
}
