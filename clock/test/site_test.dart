import 'dart:convert';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuhy_clock/src/alarm.dart';
import 'package:kuhy_clock/src/clock_channel.dart';
import 'package:kuhy_clock/src/countdown.dart';
import 'package:kuhy_clock/src/site/site_clock.dart';
import 'package:kuhy_clock/src/site/sound_dialog.dart';
import 'package:kuhy_clock/src/site/tones.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support.dart' as raw;

/// Stands in for the loudspeaker.
class FakeNoise implements SiteNoise {
  final List<String> calls = [];

  @override
  void start(Ring ring, String? sound, {required bool vibrate}) =>
      calls.add('start ${ring.label} ${sound ?? 'default'}${vibrate ? ' buzz' : ''}');

  @override
  void stop() => calls.add('stop');
}

void main() {
  late SharedPreferences prefs;
  late FakeNoise noise;
  late SiteClock page;
  late DateTime now;
  late ClockState shown;

  T at<T>(T Function() body) => withClock(Clock(() => now), body);
  Object? call(String method, [Map<String, Object?> arguments = const {}]) =>
      at(() => page.answer(method, arguments));
  Object? save(Map<String, Object?> alarm) => call('saveAlarm', {'alarm': jsonEncode(alarm)});
  void pass(Duration time) {
    now = now.add(time);
    at(page.tick);
  }

  void open() {
    noise = FakeNoise();
    page = SiteClock(prefs, noise: noise, changed: (state) => shown = ClockState.of(state));
    at(page.open);
  }

  Alarm alarm([int index = 0]) => shown.alarms[index];
  Countdown timer() => shown.timers.single;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    // A Wednesday, 9:30.
    now = raw.start;
    open();
  });

  group('alarms', () {
    test('ring at their next time, today or tomorrow, and are kept in order', () {
      expect(save(raw.alarm(id: 0, hour: 9, minute: 30)), raw.ms(DateTime(2026, 12, 24, 9, 30)));
      expect(save(raw.alarm(id: 0, hour: 9, minute: 31)), raw.ms(DateTime(2026, 12, 23, 9, 31)));
      save(raw.alarm(id: 0, hour: 9, minute: 30, label: 'Twin'));
      expect([for (final alarm in shown.alarms) alarm.id], [1, 3, 2]);
      save(raw.alarm(id: 2, hour: 6));
      expect([for (final alarm in shown.alarms) alarm.id], [2, 1, 3]);
    });

    test('ring on their days only', () {
      // Bit 0 is Monday.
      expect(save(raw.alarm(id: 0, hour: 8, days: 1)), raw.ms(DateTime(2026, 12, 28, 8, 5)));
    });

    test('are deleted, switched off and on', () {
      save(raw.alarm(id: 0));
      call('switchAlarm', {'id': 1, 'on': false});
      expect((alarm().enabled, alarm().nextAt), (false, null));
      call('switchAlarm', {'id': 1, 'on': true});
      expect(alarm().nextAt, DateTime(2026, 12, 24, 7, 5));
      call('deleteAlarm', {'id': 1});
      expect(shown.alarms, isEmpty);
    });

    test('skip one ring; one that rings once goes off', () {
      save(raw.alarm(id: 0, days: 0x7f));
      save(raw.alarm(id: 0, hour: 8));
      call('skipAlarm', {'id': 1});
      call('skipAlarm', {'id': 2});
      expect(
        (alarm().skipUntil, alarm().nextAt),
        (DateTime(2026, 12, 24, 7, 5), DateTime(2026, 12, 25, 7, 5)),
      );
      expect((alarm(1).enabled, alarm(1).skipUntil), (false, null));
    });

    test('ring until stopped; one that rings once is off then', () {
      save(raw.alarm(id: 0, hour: 9, minute: 31, label: 'Tea', sound: 'bell'));
      pass(const Duration(seconds: 59));
      expect(shown.ringing, isEmpty);
      pass(const Duration(seconds: 1));
      expect((shown.ringing.single.label, shown.ringing.single.snoozeMinutes), ('Tea', 10));
      expect(noise.calls, ['start Tea bell buzz']);
      expect(alarm().enabled, isFalse);
      call('stop');
      expect(shown.ringing, isEmpty);
      expect(noise.calls.last, 'stop');
    });

    test('ring again after a snooze, and on their next day after that', () {
      save(raw.alarm(id: 0, hour: 9, minute: 31, days: 0x7f));
      pass(const Duration(minutes: 1));
      call('later');
      expect(shown.ringing, isEmpty);
      expect(alarm().snoozedUntil, DateTime(2026, 12, 23, 9, 41));
      pass(const Duration(minutes: 10));
      expect(shown.ringing, hasLength(1));
      expect((alarm().snoozedUntil, alarm().nextAt), (null, DateTime(2026, 12, 24, 9, 31)));
    });

    test('ring one after the other, each given up after ten minutes', () {
      save(raw.alarm(id: 0, hour: 9, minute: 31, label: 'First'));
      save(raw.alarm(id: 0, hour: 9, minute: 32, label: 'Second'));
      pass(const Duration(minutes: 1));
      pass(const Duration(minutes: 1));
      expect([for (final ring in shown.ringing) ring.label], ['First', 'Second']);
      pass(const Duration(minutes: 9));
      expect(shown.ringing.single.label, 'Second');
      expect(noise.calls, ['start First default buzz', 'stop', 'start Second default buzz']);
    });

    test('are planned again when the page opens; one missed by far stays silent', () {
      save(raw.alarm(id: 0, hour: 9, minute: 40, label: 'Missed', days: 0x7f));
      save(raw.alarm(id: 0, hour: 9, minute: 55, label: 'Late'));
      save(raw.alarm(id: 0, hour: 12, label: 'Later'));
      now = DateTime(2026, 12, 23, 10);
      open();
      expect(shown.ringing.single.label, 'Late');
      expect(alarm().nextAt, DateTime(2026, 12, 24, 9, 40));
      expect(alarm(2).nextAt, DateTime(2026, 12, 23, 12, 5));
    });
  });

  group('timers', () {
    setUp(() => call('startTimer', {'lengthMs': 300000, 'label': 'Eggs'}));

    test('pause, go on, are extended and reset', () {
      expect(timer().endsAt, raw.start.add(const Duration(minutes: 5)));
      pass(const Duration(minutes: 2));
      call('extendTimer', {'id': 1});
      expect(timer().endsAt, raw.start.add(const Duration(minutes: 6)));
      call('pauseTimer', {'id': 1});
      expect((timer().running, timer().left), (false, const Duration(minutes: 4)));
      call('extendTimer', {'id': 1});
      expect(timer().left, const Duration(minutes: 5));
      call('resumeTimer', {'id': 1});
      expect(timer().endsAt, raw.start.add(const Duration(minutes: 7)));
      call('resetTimer', {'id': 1});
      expect(timer().fresh, isTrue);
      call('deleteTimer', {'id': 1});
      expect(shown.timers, isEmpty);
    });

    test('ring at their end, take another minute, and start over', () {
      pass(const Duration(minutes: 5));
      expect((shown.ringing.single.isTimer, timer().done), (true, true));
      expect(noise.calls, ['start Eggs default buzz']);
      call('later');
      expect(shown.ringing, isEmpty);
      expect(timer().endsAt, now.add(const Duration(minutes: 1)));
      pass(const Duration(minutes: 1));
      call('stop');
      call('resumeTimer', {'id': 1});
      expect(timer().endsAt, now.add(const Duration(minutes: 5)));
    });

    test('that ended while the page was closed say how long ago', () {
      now = now.add(const Duration(hours: 1));
      open();
      expect(shown.ringing.single.at, raw.start.add(const Duration(minutes: 5)));
    });
  });

  test('nothing rings: Stop and Snooze do no harm, and unknown calls are refused', () {
    call('later');
    call('stop');
    expect(shown.ringing, isEmpty);
    expect(call('canCoverLockScreen'), isTrue);
    expect(() => call('dance'), throwsA(isA<MissingPluginException>()));
  });

  test('each tone fills its round without clipping; silence has none', () {
    for (final tone in Tone.values) {
      final samples = tone.samples(8000);
      expect(samples, hasLength((tone.seconds * 8000).round()));
      final loudest = samples.reduce((a, b) => max(a.abs(), b.abs()));
      expect(loudest, allOf(greaterThan(0.2), lessThanOrEqualTo(1)));
    }
    expect(Tone.of(Alarm.silent), isNull);
    expect(Tone.of(null), Tone.beeps);
    expect(Tone.of('bell'), Tone.bell);
  });

  testWidgets('the sound picker plays what is tapped and hands back the choice', (tester) async {
    final played = <String>[];
    ({String? sound, String name})? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => picked = await chooseSound(context, null, played.add),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    Future<void> tap(String text) async {
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
    }

    await tap('Open');
    await tap('Bell');
    await tap('Choose');
    expect(picked, (sound: 'bell', name: 'Bell'));
    expect(played, ['bell']);
    await tap('Open');
    await tap('Silent');
    await tap('Choose');
    expect(picked, (sound: 'silent', name: 'Silent'));
    await tap('Open');
    await tap('Cancel');
    expect(picked, isNull);
  });
}
