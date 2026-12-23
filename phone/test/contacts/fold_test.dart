import 'package:flutter_test/flutter_test.dart';
import 'package:suite_phone/contacts/fold.dart';

void main() {
  test('finds names typed without diacritics', () {
    expect(matchesQuery('Łódź Office', const [], 'lodz'), isTrue);
    expect(matchesQuery('Żaneta Ślęzak', const [], 'slezak zan'), isTrue);
    expect(matchesQuery('Bjørn Straße', const [], 'bjorn strasse'), isTrue);
    expect(matchesQuery('Anna', const [], 'bob'), isFalse);
  });

  test('finds numbers whatever the spacing', () {
    expect(matchesQuery('Anna', ['+48 600-100 200'], '600100'), isTrue);
    expect(matchesQuery('Anna', ['+48 600-100 200'], '600 100'), isTrue);
    expect(matchesQuery('Anna', ['+48 600-100 200'], '999'), isFalse);
    expect(matchesQuery('Anna', ['123'], 'x1'), isFalse);
    expect(matchesQuery('Anna', ['123'], '  '), isTrue);
  });

  test('index letter is the plain capital, or #', () {
    expect(indexLetter('łukasz'), 'L');
    expect(indexLetter('  Ola'), 'O');
    expect(indexLetter('+48 600'), '#');
    expect(indexLetter(''), '#');
  });
}
