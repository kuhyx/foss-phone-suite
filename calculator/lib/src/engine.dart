import 'dart:math' as math;

import 'package:kuhy_calculator/src/rational.dart';

/// Why an expression has no value; [message] is what the user reads.
class CalcError implements Exception {
  const new(this.message);

  final String message;

  @override
  String toString() => message;
}

const _incomplete = CalcError('Unfinished expression');
const _divideByZero = CalcError("Can't divide by 0");
const _notReal = CalcError('Not a real number');
const _tooLarge = CalcError('Too large');

/// Past this size a power is worked out as a double instead of exactly.
const _maxExactBits = 4096;

/// A result: exact while only arithmetic was used, a double after a root, logarithm or angle.
class Value {
  const new exact(Rational this.exact) : _approx = 0;

  factory approx(double value) {
    if (value.isNaN) throw _notReal;
    if (value.isInfinite) throw _tooLarge;
    return Value._(value);
  }

  const new _(this._approx) : exact = null;

  final Rational? exact;
  final double _approx;

  double toDouble() => exact?.toDouble() ?? _approx;

  Value _combine(
    Value other,
    Rational Function(Rational a, Rational b) exactly,
    double Function(double a, double b) roughly,
  ) {
    final a = exact;
    final b = other.exact;
    return a != null && b != null
        ? Value.exact(exactly(a, b))
        : Value.approx(roughly(toDouble(), other.toDouble()));
  }

  Value operator +(Value other) => _combine(other, (a, b) => a + b, (a, b) => a + b);
  Value operator -(Value other) => _combine(other, (a, b) => a - b, (a, b) => a - b);
  Value operator *(Value other) => _combine(other, (a, b) => a * b, (a, b) => a * b);

  Value operator /(Value other) {
    if (other.isZero) throw _divideByZero;
    return _combine(other, (a, b) => a / b, (a, b) => a / b);
  }

  Value operator -() => exact == null ? Value.approx(-_approx) : Value.exact(-exact!);

  bool get isZero => exact?.isZero ?? _approx == 0;
  bool get isNegative => exact?.isNegative ?? _approx < 0;

  Value pow(Value exponent) {
    final base = exact;
    final power = exponent.exact;
    if (isZero && exponent.isNegative) throw _divideByZero;
    if (base != null && power != null && power.isInteger && power.numerator.bitLength < 32) {
      final n = power.numerator.toInt();
      if (base.bits * n.abs() <= _maxExactBits) return Value.exact(base.pow(n));
    }
    return Value.approx(math.pow(toDouble(), exponent.toDouble()).toDouble());
  }

  Value sqrt() {
    if (isNegative) throw _notReal;
    final root = exact?.sqrt();
    return root == null ? Value.approx(math.sqrt(toDouble())) : Value.exact(root);
  }

  Value factorial() {
    final n = exact;
    if (n == null || !n.isInteger || n.isNegative) throw const CalcError('Factorial needs a whole number');
    if (n.numerator > BigInt.from(1000)) throw _tooLarge;
    var product = BigInt.one;
    for (var i = 2; i <= n.numerator.toInt(); i++) {
      product *= BigInt.from(i);
    }
    return Value.exact(Rational(product, BigInt.one));
  }

  /// Digits as shown: 15 significant for an exact value, 12 for a rounded one.
  String format() {
    final value = exact ?? Rational.fromDouble(_approx);
    if (value.isZero) return '0';
    final precision = exact == null ? 12 : 15;
    final ten = Rational.fromInt(10);
    final size = value.abs();
    // The bit lengths give the exponent to within one.
    var exponent = ((size.numerator.bitLength - size.denominator.bitLength) * math.ln2 / math.ln10).floor();
    while (size.compareTo(ten.pow(exponent)) < 0) {
      exponent--;
    }
    while (size.compareTo(ten.pow(exponent + 1)) >= 0) {
      exponent++;
    }
    final scaled = size * ten.pow(precision - 1 - exponent);
    var digits = ((scaled.numerator * BigInt.two + scaled.denominator) ~/ (scaled.denominator * BigInt.two))
        .toString();
    if (digits.length > precision) exponent++;
    digits = digits.replaceFirst(RegExp(r'0+$'), '');
    final sign = value.isNegative ? '−' : '';
    if (exponent >= precision || exponent < -7) {
      final fraction = digits.length > 1 ? '.${digits.substring(1)}' : '';
      return '$sign${digits[0]}${fraction}E${exponent < 0 ? '−' : ''}${exponent.abs()}';
    }
    if (exponent < 0) return '${sign}0.${'0' * (-exponent - 1)}$digits';
    final whole = digits.padRight(exponent + 1, '0');
    final fraction = whole.substring(exponent + 1);
    return '$sign${whole.substring(0, exponent + 1)}${fraction.isEmpty ? '' : '.$fraction'}';
  }
}

/// Works out [expression]. A leading number spelled [answerText] stands for [answer] in full precision.
Value evaluate(String expression, {bool degrees = true, Value? answer, String answerText = ''}) {
  final parser = _Parser(expression, degrees: degrees, answer: answer, answerText: answerText);
  return parser.run();
}

/// Function names as the keypad writes them, longest first so `sin⁻¹` wins over `sin`.
const functionNames = ['sin⁻¹', 'cos⁻¹', 'tan⁻¹', 'sin', 'cos', 'tan', 'log', 'ln'];

final _number = RegExp(r'(?:\d+\.?\d*|\.\d+)(?:E[−-]?\d+)?');

class _Parser {
  new(this.text, {required this.degrees, required this.answer, required String answerText})
    : answerText = answerText.replaceFirst('−', '');

  final String text;
  final bool degrees;
  final Value? answer;
  final String answerText;
  int _at = 0;

  Value run() {
    final value = _sum();
    if (_at < text.length) throw _incomplete;
    return value;
  }

  bool _take(String token) {
    if (!text.startsWith(token, _at)) return false;
    _at += token.length;
    return true;
  }

  Value _sum() {
    var left = _product();
    while (true) {
      final minus = _take('−');
      if (!minus && !_take('+')) return left;
      final start = _at;
      var right = _product();
      // `200 + 10%` adds a tenth of the 200, as pocket calculators do.
      if (RegExp(r'^[\d.]+%$').hasMatch(text.substring(start, _at))) right = left * right;
      left = minus ? left - right : left + right;
    }
  }

  Value _product() {
    var left = _signed();
    while (true) {
      if (_take('×')) {
        left *= _signed();
      } else if (_take('÷')) {
        left /= _signed();
      } else if (_startsFactor()) {
        left *= _power();
      } else {
        return left;
      }
    }
  }

  /// Whether a factor follows with the × left out, as in `2π` or `(1)2`.
  bool _startsFactor() =>
      _at < text.length &&
      (RegExp(r'[\d(√πe]').hasMatch(text[_at]) || functionNames.any((name) => text.startsWith(name, _at)));

  Value _signed() => _take('−') ? -_signed() : _power();

  Value _power() {
    final base = _postfix();
    return _take('^') ? base.pow(_signed()) : base;
  }

  Value _postfix() {
    var value = _primary();
    while (true) {
      if (_take('!')) {
        value = value.factorial();
      } else if (_take('%')) {
        value /= Value.exact(Rational.fromInt(100));
      } else {
        return value;
      }
    }
  }

  Value _primary() {
    if (_take('(')) return _closed();
    if (_take('√')) return _primary().sqrt();
    if (_take('π')) return Value.approx(math.pi);
    for (final name in functionNames) {
      if (_take('$name(')) return _apply(name, _closed());
    }
    if (_take('e')) return Value.approx(math.e);
    final match = _number.matchAsPrefix(text, _at);
    if (match == null) throw _incomplete;
    final first = _at == 0 || (_at == 1 && text.startsWith('−'));
    _at = match.end;
    final exact = answer;
    if (first && exact != null && match[0] == answerText) return exact.isNegative ? -exact : exact;
    if (RegExp(r'E[−-]?\d{5}').hasMatch(match[0]!)) throw _tooLarge;
    return Value.exact(Rational.parse(match[0]!));
  }

  /// The rest of a bracket; one left open at the end of the line closes itself.
  Value _closed() {
    final value = _sum();
    if (!_take(')') && _at < text.length) throw _incomplete;
    return value;
  }

  Value _apply(String name, Value x) => switch (name) {
    'sin' => _sine(x, 0),
    'cos' => _sine(x, 90),
    'tan' => _sine(x, 0) / _sine(x, 90),
    'sin⁻¹' => _angle(math.asin(x.toDouble())),
    'cos⁻¹' => _angle(math.acos(x.toDouble())),
    'tan⁻¹' => _angle(math.atan(x.toDouble())),
    _ when x.isZero || x.isNegative => throw _notReal,
    'ln' => Value.approx(math.log(x.toDouble())),
    _ => Value.approx(_log10(x)),
  };

  static double _log10(Value x) {
    final value = math.log(x.toDouble()) / math.ln10;
    final nearest = value.roundToDouble();
    return (value - nearest).abs() < 1e-13 * (1 + nearest.abs()) ? nearest : value;
  }

  Value _angle(double radians) => Value.approx(degrees ? radians * 180 / math.pi : radians);

  /// Sine of [x] plus [shift] degrees, exact at multiples of 30° where it is rational.
  Value _sine(Value x, int shift) {
    final inDegrees = degrees ? x.toDouble() : x.toDouble() * 180 / math.pi;
    final step = inDegrees.remainder(360) / 30 + shift / 30;
    final nearest = step.roundToDouble();
    // Relative, so that a really tiny angle keeps its own sine.
    if ((step - nearest).abs() <= 1e-15 * inDegrees.abs()) {
      final half = const [0, 1, null, 2, null, 1, 0, -1, null, -2, null, -1][nearest.toInt() % 12];
      if (half != null) return Value.exact(Rational(BigInt.from(half), BigInt.two));
    }
    return Value.approx(math.sin(step * math.pi / 6));
  }
}
