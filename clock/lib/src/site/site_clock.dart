import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:flutter/services.dart';
import 'package:kuhy_clock/src/alarm.dart';
import 'package:kuhy_clock/src/clock_channel.dart';
import 'package:kuhy_clock/src/countdown.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The sound and buzz of something ringing.
abstract interface class SiteNoise {
  void start(Ring ring, String? sound, {required bool vibrate});
  void stop();
}

/// The alarms and timers of the browser version: what `ClockStore.kt` and `RingService.kt` do on a phone.
///
/// A page has nobody to wake it, so it has to call [tick] itself, and nothing rings while it is closed.
class SiteClock {
  new(this._prefs, {required this.noise, required this.changed});

  /// An alarm that is later than this stays silent, and so does one nobody stops for as long.
  static const _patience = Duration(minutes: 10);

  final SharedPreferences _prefs;
  final SiteNoise noise;

  /// Gets everything after each change, as [ClockState.of] reads it.
  final void Function(String state) changed;

  List<_Rings> _ringing = const [];
  DateTime _since = DateTime(0);

  List<Alarm> get _alarms => _read('site_alarms', Alarm.of);
  List<Countdown> get _timers => _read('site_timers', Countdown.of);

  String get state => jsonEncode({
    'alarms': [for (final alarm in _alarms) _alarmJson(alarm)],
    'timers': [for (final timer in _timers) _timerJson(timer)],
    'ringing': [
      for (final (:ring, sound: _, vibrate: _) in _ringing)
        {'id': ring.id, 'label': ring.label, 'at': _ms(ring.at), 'snoozeMinutes': ring.snoozeMinutes},
    ],
  });

  /// Plans everything afresh: the page was closed for a while, perhaps in another time zone.
  void open() {
    final now = clock.now();
    _writeAlarms([
      for (final alarm in _alarms)
        if (alarm.nextAt case final at? when at.isBefore(now.subtract(_patience)))
          _rung(alarm, now)
        else if (alarm.nextAt?.isBefore(now) ?? false)
          alarm
        else
          _planned(alarm, now, snoozedUntil: alarm.snoozedUntil, skipUntil: alarm.skipUntil),
    ]);
    tick();
  }

  /// Rings what is due.
  void tick() {
    final now = clock.now();
    bool due(DateTime? at) => at != null && !at.isAfter(now);
    final alarms = _alarms.where((alarm) => due(alarm.nextAt)).toList();
    final timers = _timers.where((timer) => due(timer.endsAt)).toList();
    for (final alarm in alarms) {
      _changeAlarm(alarm.id, (alarm) => _rung(alarm, now));
      _ring((
        ring: Ring(id: alarm.id, label: alarm.label, at: now, snoozeMinutes: alarm.snoozeMinutes),
        sound: alarm.sound,
        vibrate: alarm.vibrate,
      ));
    }
    for (final timer in timers) {
      _changeTimer(timer.id, (timer) => _timer(timer, left: Duration.zero));
      _ring((
        ring: Ring(id: timer.id, label: timer.label, at: timer.endsAt!, snoozeMinutes: 0),
        sound: null,
        vibrate: true,
      ));
    }
    if (_ringing.isNotEmpty && now.difference(_since) >= _patience) _finish();
  }

  /// Answers a call the app makes on [ClockChannel.methods].
  Object? answer(String method, Map<String, Object?> arguments) {
    int id() => arguments['id']! as int;
    final now = clock.now();
    switch (method) {
      case 'saveAlarm':
        return _save(Alarm.of(jsonDecode(arguments['alarm']! as String) as Map<String, Object?>), now);
      case 'deleteAlarm':
        _writeAlarms([..._alarms.where((alarm) => alarm.id != id())]);
      case 'switchAlarm':
        _changeAlarm(id(), (alarm) => _planned(alarm, now, enabled: arguments['on']! as bool));
      case 'skipAlarm':
        // One that rings once has nothing after it, so it goes off.
        _changeAlarm(id(), (alarm) {
          final repeats = alarm.days != 0;
          return _planned(alarm, now, enabled: repeats, skipUntil: repeats ? alarm.nextAt : null);
        });
      case 'startTimer':
        final length = Duration(milliseconds: arguments['lengthMs']! as int);
        final label = arguments['label']! as String;
        _writeTimers([
          ..._timers,
          Countdown(id: _newId(), length: length, label: label, left: length, endsAt: now.add(length)),
        ]);
      case 'pauseTimer':
        _changeTimer(id(), (timer) => _timer(timer, left: timer.leftAt(now)));
      case 'resumeTimer':
        _changeTimer(id(), (timer) {
          final left = timer.done ? timer.length : timer.left;
          return _timer(timer, left: left, endsAt: timer.endsAt ?? now.add(left));
        });
      case 'extendTimer':
        _changeTimer(id(), (timer) => _extended(timer, now));
      case 'resetTimer':
        _changeTimer(id(), (timer) => _timer(timer, left: timer.length));
      case 'deleteTimer':
        _writeTimers([..._timers.where((timer) => timer.id != id())]);
      case 'later':
        _later(now);
      case 'stop':
        _finish();
      case 'canCoverLockScreen':
        return true;
      default:
        throw MissingPluginException(method);
    }
    return null;
  }

  int _save(Alarm alarm, DateTime now) {
    final saved = _planned(alarm, now, id: alarm.id == 0 ? _newId() : alarm.id, enabled: true);
    _writeAlarms([..._alarms.where((other) => other.id != saved.id), saved]);
    return _ms(saved.nextAt);
  }

  void _ring(_Rings rings) {
    _ringing = [..._ringing, rings];
    _ringing.length == 1 ? _begin() : changed(state);
  }

  void _begin() {
    final (:ring, :sound, :vibrate) = _ringing.first;
    _since = clock.now();
    noise.start(ring, sound, vibrate: vibrate);
    changed(state);
  }

  void _later(DateTime now) {
    final ring = _ringing.firstOrNull?.ring;
    if (ring == null) return;
    if (ring.isTimer) {
      _changeTimer(ring.id, (timer) => _extended(timer, now));
    } else {
      final until = now.add(Duration(minutes: ring.snoozeMinutes));
      _changeAlarm(
        ring.id,
        (alarm) => _planned(alarm, now, enabled: true, snoozedUntil: until, skipUntil: alarm.skipUntil),
      );
    }
    _finish();
  }

  /// Ends the first ring and goes on with the one behind it, if any.
  void _finish() {
    noise.stop();
    _ringing = [..._ringing.skip(1)];
    if (_ringing.isEmpty) {
      changed(state);
    } else {
      _begin();
    }
  }

  void _changeAlarm(int id, Alarm Function(Alarm alarm) change) => _writeAlarms([
    for (final alarm in _alarms)
      if (alarm.id == id) change(alarm) else alarm,
  ]);

  void _changeTimer(int id, Countdown Function(Countdown timer) change) => _writeTimers([
    for (final timer in _timers)
      if (timer.id == id) change(timer) else timer,
  ]);

  void _writeAlarms(List<Alarm> alarms) {
    int order(Alarm alarm) => alarm.hour * 60 + alarm.minute;
    alarms.sort((a, b) => order(a) == order(b) ? a.id.compareTo(b.id) : order(a).compareTo(order(b)));
    _write('site_alarms', [for (final alarm in alarms) _alarmJson(alarm)]);
  }

  void _writeTimers(List<Countdown> timers) =>
      _write('site_timers', [for (final timer in timers) _timerJson(timer)]);

  List<T> _read<T>(String key, T Function(Map<String, Object?> raw) of) => [
    for (final raw in jsonDecode(_prefs.getString(key) ?? '[]') as List<Object?>)
      of(raw! as Map<String, Object?>),
  ];

  void _write(String key, List<Object?> all) {
    _prefs.setString(key, jsonEncode(all)).ignore();
    changed(state);
  }

  int _newId() {
    final id = (_prefs.getInt('site_last_id') ?? 0) + 1;
    _prefs.setInt('site_last_id', id).ignore();
    return id;
  }
}

typedef _Rings = ({Ring ring, String? sound, bool vibrate});

int _ms(DateTime? time) => time?.millisecondsSinceEpoch ?? 0;

Map<String, Object?> _alarmJson(Alarm alarm) => {
  ...alarm.toJson(),
  'snoozedUntil': _ms(alarm.snoozedUntil),
  'skipUntil': _ms(alarm.skipUntil),
  'nextAt': _ms(alarm.nextAt),
};

Map<String, Object?> _timerJson(Countdown timer) => {
  'id': timer.id,
  'lengthMs': timer.length.inMilliseconds,
  'label': timer.label,
  'leftMs': timer.left.inMilliseconds,
  'endsAt': _ms(timer.endsAt),
};

/// [alarm] with its next ring worked out afresh; a snooze or skip that is not given is forgotten.
Alarm _planned(
  Alarm alarm,
  DateTime now, {
  int? id,
  bool? enabled,
  DateTime? snoozedUntil,
  DateTime? skipUntil,
}) {
  final on = enabled ?? alarm.enabled;
  return Alarm(
    id: id ?? alarm.id,
    hour: alarm.hour,
    minute: alarm.minute,
    days: alarm.days,
    enabled: on,
    label: alarm.label,
    sound: alarm.sound,
    soundName: alarm.soundName,
    vibrate: alarm.vibrate,
    snoozeMinutes: alarm.snoozeMinutes,
    snoozedUntil: snoozedUntil,
    skipUntil: skipUntil,
    nextAt: on ? _next(alarm, now, snoozedUntil, skipUntil) : null,
  );
}

/// What is left once it has started ringing: the next day it repeats on, or nothing.
Alarm _rung(Alarm alarm, DateTime now) =>
    _planned(alarm, now, enabled: alarm.days != 0, skipUntil: alarm.skipUntil);

DateTime _next(Alarm alarm, DateTime now, DateTime? snoozedUntil, DateTime? skipUntil) {
  if (snoozedUntil != null && snoozedUntil.isAfter(now)) return snoozedUntil;
  final from = skipUntil != null && skipUntil.isAfter(now) ? skipUntil : now;
  for (var day = 0; ; day++) {
    // A time the clocks jump over in spring rings as much later as they jump.
    final at = DateTime(from.year, from.month, from.day + day, alarm.hour, alarm.minute);
    if (at.isAfter(from) && (alarm.days == 0 || alarm.on(at.weekday - 1))) return at;
  }
}

Countdown _timer(Countdown timer, {required Duration left, DateTime? endsAt}) =>
    Countdown(id: timer.id, length: timer.length, label: timer.label, left: left, endsAt: endsAt);

/// One minute more; one that has rung starts again with that minute.
Countdown _extended(Countdown timer, DateTime now) {
  const minute = Duration(minutes: 1);
  if (timer.endsAt case final end?) return _timer(timer, left: timer.left, endsAt: end.add(minute));
  if (timer.done) return _timer(timer, left: Duration.zero, endsAt: now.add(minute));
  return _timer(timer, left: timer.left + minute);
}
