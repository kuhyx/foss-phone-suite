import 'package:flutter_test/flutter_test.dart';
import 'package:suite_phone/sms/text/parts.dart';

void main() {
  test('plain text has 160 characters in one part, 153 in each of several', () {
    expect(countParts(''), (parts: 1, left: 160, unicode: false));
    expect(countParts('a' * 160), (parts: 1, left: 0, unicode: false));
    expect(countParts('a' * 161), (parts: 2, left: 145, unicode: false));
    expect(countParts('a' * 307), (parts: 3, left: 152, unicode: false));
  });

  test('one Polish letter makes the whole text 70 characters a part', () {
    expect(countParts('ą'), (parts: 1, left: 69, unicode: true));
    expect(countParts('ż' * 70), (parts: 1, left: 0, unicode: true));
    expect(countParts('ż' * 71), (parts: 2, left: 63, unicode: true));
    expect(countParts('óé').unicode, isTrue);
    expect(countParts('òé').unicode, isFalse);
  });

  test('the euro sign and brackets take two places and are never cut', () {
    expect(countParts('€').left, 158);
    expect(countParts(r'[]{}^~|\').left, 144);
    // 152 + 2 does not fit into 153, so the sign opens the second part.
    expect(countParts('${'a' * 152}€${'a' * 10}').left, 141);
  });

  test('an emoji is never cut in half', () {
    expect(countParts('😀').left, 68);
    // 66 + 2 does not fit into 67.
    expect(countParts('${'ą' * 66}😀${'ą' * 5}'), (
      parts: 2,
      left: 60,
      unicode: true,
    ));
    // A family is one character of 11 units.
    expect(countParts('${'ą' * 60}👨‍👩‍👧‍👦').parts, 2);
    expect(countParts('${'ą' * 60}👨‍👩‍👧‍👦').left, 56);
  });

  test('a letter with more marks than a part holds is still counted', () {
    expect(countParts('a${'\u0301' * 99}'), (
      parts: 2,
      left: 34,
      unicode: true,
    ));
  });
}
