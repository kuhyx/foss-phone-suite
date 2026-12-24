import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:kuhy_diagnostics/src/check.dart';
import 'package:kuhy_diagnostics/src/device.dart';
import 'package:kuhy_diagnostics/src/judge.dart';

void main() {
  /// Readings around [value] that tremble as a live sensor's do.
  List<List<double>> live(double value, [double noise = 0.01]) => [
    for (var i = 0; i < 20; i++) [0, 0, value + (i.isEven ? noise : -noise)],
  ];

  void expectJudged(Result result, Outcome outcome, String note) {
    expect(result.note, note);
    expect(result.outcome, outcome);
  }

  test('a sensor the phone lacks is no failure', () {
    expectJudged(judgeSensor(Check.compass, null), Outcome.absent, 'This phone has none');
  });

  test('a sensor that says nothing, or always the same, is broken', () {
    expectJudged(judgeSensor(Check.compass, []), Outcome.failed, 'Sends no readings');
    expectJudged(
      judgeSensor(Check.gyroscope, live(0, 0)),
      Outcome.failed,
      'Stuck: every reading is the same',
    );
    expectJudged(judgeSensor(Check.barometer, live(1013, 0)), Outcome.passed, '1013 hPa');
  });

  test('motion sensor feels the pull of the Earth', () {
    expectJudged(
      judgeSensor(Check.accelerometer, live(9.79)),
      Outcome.passed,
      '9.79 m/s², the Earth pulls with 9.81',
    );
    expectJudged(
      judgeSensor(Check.accelerometer, live(4)),
      Outcome.failed,
      '4.00 m/s² instead of 9.81. Lay the phone still and try again.',
    );
  });

  test('gyroscope, compass and barometer have their own limits', () {
    expectJudged(judgeSensor(Check.gyroscope, live(0.02)), Outcome.passed, '0.02 rad/s at rest');
    expectJudged(
      judgeSensor(Check.gyroscope, live(2)),
      Outcome.failed,
      '2.00 rad/s at rest. Lay the phone still and try again.',
    );
    expectJudged(judgeSensor(Check.compass, live(48)), Outcome.passed, '48 µT, the Earth has 25 to 65');
    expectJudged(
      judgeSensor(Check.compass, live(400)),
      Outcome.failed,
      '400 µT, the Earth has 25 to 65. Take the phone away from magnets and metal and try again.',
    );
    expectJudged(
      judgeSensor(Check.barometer, live(20)),
      Outcome.failed,
      '20 hPa, no place on Earth has that',
    );
  });

  test('vibration has to shake the motion sensor', () {
    expectJudged(judgeVibration(live(9.8), live(9.8, 1)), Outcome.passed, 'The motion sensor feels it');
    expectJudged(
      judgeVibration(live(9.8), live(9.8)),
      Outcome.failed,
      'The phone was told to vibrate, but its motion sensor felt nothing. '
      'If you felt nothing either, the motor is broken.',
    );
    // A hand that holds the phone sways it, before as well as during the vibration.
    List<List<double>> held(double motor) => [
      for (var i = 0; i < 100; i++) [0, sin(i / 15), 9.8 + (i.isEven ? motor : -motor)],
    ];
    expectJudged(judgeVibration(held(0.01), held(0.5)), Outcome.passed, 'The motion sensor feels it');
    expect(judgeVibration(held(0.01), held(0.01)).outcome, Outcome.failed);
    expectJudged(judgeVibration(null, null), Outcome.untested, 'No motion sensor to feel it');
  });

  Battery battery({
    int level = 50,
    String health = 'good',
    double? charge = 2100,
    double? capacity = 4400,
    int? cycles = 512,
  }) => Battery.of({
    'level': level,
    'health': health,
    'temperature': 33.9,
    'charge': charge,
    'capacity': capacity,
    'cycles': cycles,
    'plugged': false,
  });

  test('battery wear comes from what it holds now', () {
    expectJudged(
      judgeBattery(battery()),
      Outcome.passed,
      'Holds about 4200 of 4400 mAh (95 %), charged 512 times, 34\u00a0°C',
    );
    expectJudged(
      judgeBattery(battery(charge: 1500, cycles: null)),
      Outcome.failed,
      'Worn out: well under 80 % of what it held when new. Holds about 3000 of 4400 mAh (68 %), 34\u00a0°C',
    );
  });

  test('a battery near the line is worn, not broken', () {
    // One battery on one day: the emptier it is, the more it seems to hold.
    for (final (level, charge, share) in [
      (23, 888.0, 88),
      (45, 1657.0, 83),
      (80, 2810.0, 80),
      (77, 2700.0, 80),
    ]) {
      final result = judgeBattery(battery(level: level, charge: charge, capacity: 4410));
      expect(result.outcome, Outcome.passed);
      expect(result.note, contains('($share %)'));
    }
    expectJudged(
      judgeBattery(battery(charge: 1716, cycles: 807)),
      Outcome.passed,
      'Worn: about 80 % of what it held when new. Holds about 3432 of 4400 mAh (78 %), charged 807 times, 34\u00a0°C',
    );
    expect(judgeBattery(battery(charge: 1716, health: 'dead')).outcome, Outcome.failed);
    expect(judgeBattery(battery(charge: 1650)).outcome, Outcome.passed);
    expect(judgeBattery(battery(charge: 1649)).outcome, Outcome.failed);
  });

  test('battery wear is not guessed from too little', () {
    expectJudged(judgeBattery(battery(level: 10)), Outcome.passed, 'Charged 512 times, 34\u00a0°C');
    expectJudged(judgeBattery(battery(charge: null, cycles: 1)), Outcome.passed, 'Charged once, 34\u00a0°C');
    expectJudged(judgeBattery(battery(capacity: null, cycles: null)), Outcome.passed, '34\u00a0°C');
  });

  test('a battery Android calls broken fails', () {
    expectJudged(
      judgeBattery(battery(health: 'dead', charge: null, cycles: null)),
      Outcome.failed,
      'Android says: dead. 34\u00a0°C',
    );
  });

  test('radios are proven by being on', () {
    expectJudged(judgeRadio(RadioState.absent), Outcome.absent, 'This phone has none');
    expectJudged(judgeRadio(RadioState.on), Outcome.passed, 'Works');
    expectJudged(
      judgeRadio(RadioState.off),
      Outcome.untested,
      'It is off. Turn it on and try again; if it stays off, it is broken.',
    );
    expectJudged(judgeSim(RadioState.off), Outcome.untested, 'No SIM card answers');
    expectJudged(judgeSim(RadioState.on), Outcome.passed, 'The SIM card answers');
    expectJudged(judgeSim(RadioState.absent), Outcome.absent, 'This phone has none');
  });

  test('speakers name the silent side', () {
    const long = Duration(milliseconds: 700);
    const short = Duration(milliseconds: 100);
    expectJudged(judgeSpeakers(long, long), Outcome.passed, 'The microphone hears both');
    expectJudged(
      judgeSpeakers(short, long),
      Outcome.failed,
      'The microphone does not hear the top one. Go to a quiet place, uncover the speakers and try again.',
    );
    expectJudged(
      judgeSpeakers(long, short),
      Outcome.failed,
      'The microphone does not hear the bottom one. Go to a quiet place, uncover the speakers and try again.',
    );
    expectJudged(
      judgeSpeakers(short, short),
      Outcome.failed,
      'The microphone does not hear them. Go to a quiet place, uncover the speakers and try again.',
    );
  });
}
