import 'package:flutter_test/flutter_test.dart';
import 'package:suite_phone/calls/t9.dart';

void main() {
  test('digits spell the start of any word of a name', () {
    expect(t9Matches('Łukasz Nowak', const [], '585'), isTrue); // luk
    expect(t9Matches('Łukasz Nowak', const [], '669'), isTrue); // now
    expect(t9Matches('Łukasz Nowak', const [], '58527'), isTrue); // lukas
    expect(t9Matches('Łukasz Nowak', const [], '852'), isFalse);
  });

  test('digits match inside numbers, and several words', () {
    expect(t9Matches('Anna', ['600 100 200'], '0010'), isTrue);
    expect(t9Matches('Jan Kowalski', const [], '526569'), isTrue); // jankow
    expect(t9Matches('Anna', ['600'], ''), isFalse);
    expect(t9Matches('Anna', ['600'], '*#'), isFalse);
  });
}
