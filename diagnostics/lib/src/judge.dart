import 'dart:math';

import 'package:kuhy_diagnostics/src/check.dart';
import 'package:kuhy_diagnostics/src/device.dart';

/// What readings and measurements say about a part: numbers in, verdict out.

Result judgeSensor(Check check, List<List<double>>? readings) {
  if (readings == null) return const Result.absent();
  if (readings.isEmpty) return const Result.failed('Sends no readings');
  final value = _average(readings);
  // Air pressure can hold still for a second; motion and magnetism never do.
  if (check != Check.barometer && _spread(readings) == 0) {
    return const Result.failed('Stuck: every reading is the same');
  }
  return switch (check) {
    Check.accelerometer when (value - 9.81).abs() < 0.5 => Result.passed(
      '${value.toStringAsFixed(2)} m/s², the Earth pulls with 9.81',
    ),
    Check.accelerometer => Result.failed(
      '${value.toStringAsFixed(2)} m/s² instead of 9.81. Lay the phone still and try again.',
    ),
    Check.gyroscope when value < 0.5 => Result.passed('${value.toStringAsFixed(2)} rad/s at rest'),
    Check.gyroscope => Result.failed(
      '${value.toStringAsFixed(2)} rad/s at rest. Lay the phone still and try again.',
    ),
    Check.compass when value > 15 && value < 100 => Result.passed(
      '${value.round()} µT, the Earth has 25 to 65',
    ),
    Check.compass => Result.failed(
      '${value.round()} µT, the Earth has 25 to 65. '
      'Take the phone away from magnets and metal and try again.',
    ),
    _ when value > 500 && value < 1100 => Result.passed('${value.round()} hPa'),
    _ => Result.failed('${value.round()} hPa, no place on Earth has that'),
  };
}

Result judgeVibration(List<List<double>>? still, List<List<double>>? shaken) {
  if (still == null || shaken == null) return const Result.untested('No motion sensor to feel it');
  return _jitter(shaken) > max(0.1, 3 * _jitter(still))
      ? const Result.passed('The motion sensor feels it')
      : const Result.failed(
          'The phone was told to vibrate, but its motion sensor felt nothing. '
          'If you felt nothing either, the motor is broken.',
        );
}

/// Average change from one reading to the next. The motor shakes many times a second;
/// the hand that holds the phone moves so slowly that it hardly counts.
double _jitter(List<List<double>> readings) {
  var sum = 0.0;
  for (var i = 1; i < readings.length; i++) {
    sum += _length([for (final (axis, value) in readings[i].indexed) value - readings[i - 1][axis]]);
  }
  return sum / max(1, readings.length - 1);
}

double _length(List<double> reading) => sqrt(reading.fold(0, (sum, value) => sum + value * value));

double _average(List<List<double>> readings) =>
    readings.map(_length).fold<double>(0, (sum, value) => sum + value) / readings.length;

/// Standard deviation of the strength.
double _spread(List<List<double>> readings) {
  if (readings.isEmpty) return 0;
  final average = _average(readings);
  final squares = readings.map((reading) => pow(_length(reading) - average, 2));
  return sqrt(squares.fold<double>(0, (sum, value) => sum + value) / readings.length);
}

/// Under this share of its first capacity a battery counts as worn; Android draws the same line.
const _worn = 0.8;

/// Under this share the battery fails. The share is an estimate: on one battery it read 88 % when
/// nearly empty and 80 % when nearly full, so just under [_worn] proves nothing.
const _wornOut = 0.75;

/// Under this level a small error in the percentage makes a big one in the capacity.
const _enoughLevel = 20;

Result judgeBattery(Battery battery) {
  final Battery(:charge, :capacity, :cycles) = battery;
  final facts = <String>[];
  var wear = '';
  var problem = switch (battery.health) {
    'good' || 'unknown' || 'cold' => '',
    final health => 'Android says: $health. ',
  };
  if (charge != null && capacity != null && battery.level >= _enoughLevel) {
    final full = charge * 100 / battery.level;
    final share = full / capacity;
    facts.add('Holds about ${full.round()} of ${capacity.round()} mAh (${(share * 100).round()} %)');
    final line = '${(_worn * 100).round()} % of what it held when new. ';
    if (share < _wornOut) {
      problem = 'Worn out: well under $line$problem';
    } else if (share < _worn) {
      wear = 'Worn: about $line';
    }
  }
  if (cycles != null) facts.add(cycles == 1 ? 'charged once' : 'charged $cycles times');
  facts.add('${battery.temperature.round()}\u00a0°C');
  final note = facts.join(', ');
  final text = '$problem$wear${note[0].toUpperCase()}${note.substring(1)}';
  return problem.isEmpty ? Result.passed(text) : Result.failed(text);
}

/// A chip that is dead cannot be turned on, so being on is the proof.
Result judgeRadio(RadioState state) => switch (state) {
  RadioState.absent => const Result.absent(),
  RadioState.off => const Result.untested(
    'It is off. Turn it on and try again; if it stays off, it is broken.',
  ),
  RadioState.on => const Result.passed('Works'),
};

Result judgeSim(RadioState state) => switch (state) {
  RadioState.absent => const Result.absent(),
  RadioState.off => const Result.untested('No SIM card answers'),
  RadioState.on => const Result.passed('The SIM card answers'),
};

/// [top] and [bottom] say how long the microphone heard each speaker's own pitch.
Result judgeSpeakers(Duration top, Duration bottom) {
  const enough = Duration(milliseconds: 300);
  final silent = switch ((top >= enough, bottom >= enough)) {
    (true, true) => null,
    (false, true) => 'the top one',
    (true, false) => 'the bottom one',
    (false, false) => 'them',
  };
  return silent == null
      ? const Result.passed('The microphone hears both')
      : Result.failed(
          'The microphone does not hear $silent. '
          'Go to a quiet place, uncover the speakers and try again.',
        );
}
