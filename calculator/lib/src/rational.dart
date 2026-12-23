import 'dart:math' as math;

import 'package:flutter/foundation.dart';

/// An exact fraction in lowest terms, so 0.1 + 0.2 is 0.3 and 1 ÷ 3 × 3 is 1.
@immutable
class Rational implements Comparable<Rational> {
  factory(BigInt numerator, BigInt denominator) {
    if (denominator == BigInt.zero) throw ArgumentError.value(denominator, 'denominator', 'is zero');
    final sign = denominator.isNegative ? -BigInt.one : BigInt.one;
    final divisor = numerator.gcd(denominator) * sign;
    return Rational._(numerator ~/ divisor, denominator ~/ divisor);
  }

  factory fromInt(int value) => Rational._(BigInt.from(value), BigInt.one);

  /// Reads digits with an optional `.` and `E` exponent (`E−5` or `E-5`).
  factory parse(String text) {
    final parts = text.replaceAll('−', '-').split('E');
    final dot = parts.first.indexOf('.');
    final digits = parts.first.replaceFirst('.', '');
    final decimals = dot < 0 ? 0 : digits.length - dot;
    final exponent = (parts.length > 1 ? int.parse(parts[1]) : 0) - decimals;
    final value = Rational._(BigInt.parse(digits), BigInt.one);
    return value * Rational.fromInt(10).pow(exponent);
  }

  /// The exact value of a finite double.
  factory fromDouble(double value) {
    var scaled = value;
    var shift = 0;
    while (scaled != scaled.truncateToDouble()) {
      scaled *= 2;
      shift++;
    }
    return Rational(BigInt.from(scaled), BigInt.one << shift);
  }

  const new _(this.numerator, this.denominator);

  final BigInt numerator;
  final BigInt denominator;

  bool get isInteger => denominator == BigInt.one;
  bool get isZero => numerator == BigInt.zero;
  bool get isNegative => numerator.isNegative;
  int get bits => numerator.bitLength + denominator.bitLength;

  Rational operator +(Rational other) => Rational(
    numerator * other.denominator + other.numerator * denominator,
    denominator * other.denominator,
  );

  Rational operator -(Rational other) => this + -other;

  Rational operator -() => Rational._(-numerator, denominator);

  Rational operator *(Rational other) =>
      Rational(numerator * other.numerator, denominator * other.denominator);

  Rational operator /(Rational other) =>
      Rational(numerator * other.denominator, denominator * other.numerator);

  Rational abs() => isNegative ? -this : this;

  Rational pow(int exponent) => exponent < 0
      ? Rational(denominator.pow(-exponent), numerator.pow(-exponent))
      : Rational._(numerator.pow(exponent), denominator.pow(exponent));

  /// The exact square root, or null when it is irrational.
  Rational? sqrt() {
    final n = _sqrt(numerator);
    final d = _sqrt(denominator);
    return n == null || d == null ? null : Rational._(n, d);
  }

  static BigInt? _sqrt(BigInt value) {
    if (value < BigInt.two) return value;
    var guess = BigInt.one << (value.bitLength + 1) ~/ 2;
    while (true) {
      final next = (guess + value ~/ guess) >> 1;
      if (next >= guess) return guess * guess == value ? guess : null;
      guess = next;
    }
  }

  double toDouble() {
    if (bits < 1000) return numerator / denominator;
    // Past 1.8e308 a BigInt turns into infinity, so divide down to 64 bits first.
    final shift = 64 - numerator.bitLength + denominator.bitLength;
    final quotient = shift < 0 ? numerator ~/ (denominator << -shift) : (numerator << shift) ~/ denominator;
    return quotient.toDouble() * math.pow(2.0, -shift);
  }

  @override
  int compareTo(Rational other) => (numerator * other.denominator).compareTo(other.numerator * denominator);

  @override
  bool operator ==(Object other) =>
      other is Rational && other.numerator == numerator && other.denominator == denominator;

  @override
  int get hashCode => Object.hash(numerator, denominator);

  @override
  String toString() => isInteger ? '$numerator' : '$numerator/$denominator';
}
