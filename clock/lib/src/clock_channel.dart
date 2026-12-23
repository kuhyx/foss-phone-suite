import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:kuhy_clock/src/alarm.dart';
import 'package:kuhy_clock/src/countdown.dart';

/// Something ringing right now: an alarm, or a timer when [snoozeMinutes] is 0.
class Ring {
  const new({required this.id, required this.label, required this.at, required this.snoozeMinutes});

  factory of(Map<String, Object?> raw) => Ring(
    id: raw['id']! as int,
    label: raw['label']! as String,
    at: DateTime.fromMillisecondsSinceEpoch(raw['at']! as int),
    snoozeMinutes: raw['snoozeMinutes']! as int,
  );

  final int id;
  final String label;
  final DateTime at;
  final int snoozeMinutes;

  bool get isTimer => snoozeMinutes == 0;
}

/// Everything the Android side keeps; it sends all of it after each change.
class ClockState {
  const new({this.alarms = const [], this.timers = const [], this.ringing = const []});

  factory of(String json) {
    final raw = jsonDecode(json) as Map<String, Object?>;
    List<T> all<T>(String name, T Function(Map<String, Object?> raw) read) => [
      for (final item in raw[name]! as List<Object?>) read(item! as Map<String, Object?>),
    ];
    return ClockState(
      alarms: all('alarms', Alarm.of),
      timers: all('timers', Countdown.of),
      ringing: all('ringing', Ring.of),
    );
  }

  final List<Alarm> alarms;
  final List<Countdown> timers;
  final List<Ring> ringing;
}

/// The Android side: it keeps the alarms and timers and rings them, with the app open or not.
class ClockChannel {
  const new();

  static const methods = MethodChannel('kuhy_clock/clock');
  static const events = EventChannel('kuhy_clock/events');

  Stream<ClockState> get states => events.receiveBroadcastStream().map((raw) => ClockState.of(raw as String));

  /// Calls [show] with the page Android wants the open app to turn to.
  void onShow(void Function(String page) show) =>
      methods.setMethodCallHandler((call) async => show(call.arguments as String));

  /// Adds or replaces [alarm], switched on, and returns when it rings.
  Future<DateTime> saveAlarm(Alarm alarm) async => DateTime.fromMillisecondsSinceEpoch(
    (await methods.invokeMethod<int>('saveAlarm', {'alarm': jsonEncode(alarm.toJson())}))!,
  );

  Future<void> deleteAlarm(int id) => _change('deleteAlarm', id);
  Future<void> skipAlarm(int id) => _change('skipAlarm', id);
  Future<void> switchAlarm(int id, {required bool on}) =>
      methods.invokeMethod<void>('switchAlarm', {'id': id, 'on': on});

  Future<void> startTimer(Duration length, String label) =>
      methods.invokeMethod<void>('startTimer', {'lengthMs': length.inMilliseconds, 'label': label});
  Future<void> pauseTimer(int id) => _change('pauseTimer', id);
  Future<void> resumeTimer(int id) => _change('resumeTimer', id);
  Future<void> extendTimer(int id) => _change('extendTimer', id);
  Future<void> resetTimer(int id) => _change('resetTimer', id);
  Future<void> deleteTimer(int id) => _change('deleteTimer', id);

  /// Snoozes the alarm that rings, or gives the timer another minute.
  Future<void> later() => methods.invokeMethod<void>('later');
  Future<void> stop() => methods.invokeMethod<void>('stop');

  Future<bool> canCoverLockScreen() async => (await methods.invokeMethod<bool>('canCoverLockScreen'))!;
  Future<void> coverLockScreenSettings() => methods.invokeMethod<void>('coverLockScreenSettings');

  /// The phone's own sound picker; null when nothing was chosen.
  Future<({String? sound, String name})?> pickSound(String? current) async {
    final raw = await methods.invokeMapMethod<String, String?>('pickSound', {'sound': current});
    return raw == null ? null : (sound: raw['sound'], name: raw['name'] ?? '');
  }

  Future<void> _change(String method, int id) => methods.invokeMethod<void>(method, {'id': id});
}
