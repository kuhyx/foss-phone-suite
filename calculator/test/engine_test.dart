import 'package:flutter_test/flutter_test.dart';
import 'package:kuhy_calculator/src/engine.dart';
import 'package:kuhy_calculator/src/rational.dart';

String calc(String text, {bool degrees = true}) {
  try {
    return evaluate(text, degrees: degrees).format();
  } on CalcError catch (e) {
    return '$e';
  }
}

void main() {
  final cases = {
    // Exact arithmetic, precedence and signs.
    '0.1+0.2': '0.3',
    '1÷3×3': '1',
    '2+3×4': '14',
    '(2+3)×4': '20',
    '10−2−3': '5',
    '−2^2': '−4',
    '(−2)^2': '4',
    '2^3^2': '512',
    '2^−2': '0.25',
    '3×−2': '−6',
    '2(3+4)': '14',
    '(1+1)3': '6',
    '(2+3': '5',
    '.5+5.': '5.5',
    '1÷3': '0.333333333333333',
    '2÷3': '0.666666666666667',
    '0×5': '0',
    '1.5E3+1': '1501',
    '2E−3×2': '0.004',
    // Percent.
    '50%': '0.5',
    '200+10%': '220',
    '200−10%': '180',
    '200×10%': '20',
    '200+10%×2': '200.2',
    // Size of the shown number.
    '10^14': '100000000000000',
    '10^15': '1E15',
    '1.25×10^20': '1.25E20',
    '1÷10^7': '0.0000001',
    '−1÷10^8': '−1E−8',
    '9999999999999999': '1E16',
    '2^10000': 'Too large',
    '1^999999': '1',
    // Roots, factorials, constants, logarithms.
    '√9': '3',
    '√(9÷4)': '1.5',
    '√2': '1.41421356237',
    '√2^2': '2',
    '√0+√1': '1',
    '2√8': '5.65685424949',
    '5!': '120',
    '20!': '2.43290200817664E18',
    '2π': '6.28318530718',
    'e^1': '2.71828182846',
    '−π': '−3.14159265359',
    'ln(e)': '1',
    'log(1000)': '3',
    'log(2)': '0.301029995664',
    '4^0.5': '2',
    '1000!÷999!': '1000',
    // Angles in degrees.
    'sin(30)': '0.5',
    'sin(−30)': '−0.5',
    'sin(180)': '0',
    'cos(60)': '0.5',
    'cos(90)': '0',
    'tan(45)': '1',
    'sin(45)': '0.707106781187',
    'sin(0)+cos(0)': '1',
    'sin⁻¹(0.5)': '30',
    'cos⁻¹(0)': '90',
    'tan⁻¹(1)': '45',
    // Errors.
    '1÷0': "Can't divide by 0",
    '0^−1': "Can't divide by 0",
    'tan(90)': "Can't divide by 0",
    '√(−1)': 'Not a real number',
    'ln(0)': 'Not a real number',
    'sin⁻¹(2)': 'Not a real number',
    '(−8)^0.5': 'Not a real number',
    '2.5!': 'Factorial needs a whole number',
    '1001!': 'Too large',
    '1E99999': 'Too large',
    'e^1000': 'Too large',
    '2+': 'Unfinished expression',
    '1.2.3': 'Unfinished expression',
    '(1.2.3)': 'Unfinished expression',
    '2)': 'Unfinished expression',
    '': 'Unfinished expression',
  };
  for (final MapEntry(:key, :value) in cases.entries) {
    test('"$key" is $value', () => expect(calc(key), value));
  }

  test('radians', () {
    expect(calc('sin(π)', degrees: false), '0');
    expect(calc('sin(π÷6)', degrees: false), '0.5');
    expect(calc('cos(100π)', degrees: false), '1');
    expect(calc('sin(1E−12)', degrees: false), '1E−12');
    expect(calc('tan⁻¹(1)', degrees: false), '0.785398163397');
  });

  test('a continued answer keeps full precision', () {
    final third = evaluate('1÷3');
    expect(evaluate('0.333333333333333×3', answer: third, answerText: third.format()).format(), '1');
    final minus = evaluate('−1÷3');
    expect(evaluate('−0.333333333333333×3', answer: minus, answerText: minus.format()).format(), '−1');
    expect(
      evaluate('1+0.333333333333333', answer: third, answerText: third.format()).exact,
      isNot(third.exact),
    );
  });

  test('rational numbers', () {
    final half = Rational(BigInt.from(-2), BigInt.from(-4));
    expect(half, Rational.parse('0.5'));
    expect(half.hashCode, Rational.fromDouble(0.5).hashCode);
    expect('$half ${Rational.fromInt(3)}', '1/2 3');
    expect(half.sqrt(), isNull);
    expect(() => Rational(BigInt.one, BigInt.zero), throwsArgumentError);
    final huge = Rational.fromInt(10).pow(400);
    expect(huge.toDouble(), double.infinity);
    expect((-huge).toDouble(), double.negativeInfinity);
    expect(((huge + Rational.fromInt(1)) / huge).toDouble(), 1);
  });
}
