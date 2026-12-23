const dayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

DateTime? _time(Object? ms) => ms == null || ms == 0 ? null : DateTime.fromMillisecondsSinceEpoch(ms as int);

/// One alarm, as the Android side keeps it. Bit 0 of [days] is Monday; no days means it rings once.
class Alarm {
  const new({
    required this.hour,
    required this.minute,
    this.id = 0,
    this.days = 0,
    this.enabled = true,
    this.label = '',
    this.sound,
    this.soundName = '',
    this.vibrate = true,
    this.snoozeMinutes = 10,
    this.snoozedUntil,
    this.skipUntil,
    this.nextAt,
  });

  factory of(Map<String, Object?> raw) => Alarm(
    id: raw['id']! as int,
    hour: raw['hour']! as int,
    minute: raw['minute']! as int,
    days: raw['days']! as int,
    enabled: raw['enabled']! as bool,
    label: raw['label']! as String,
    sound: raw['sound'] as String?,
    soundName: raw['soundName']! as String,
    vibrate: raw['vibrate']! as bool,
    snoozeMinutes: raw['snoozeMinutes']! as int,
    snoozedUntil: _time(raw['snoozedUntil']),
    skipUntil: _time(raw['skipUntil']),
    nextAt: _time(raw['nextAt']),
  );

  static const silent = 'silent';

  /// 0 until Android has saved it.
  final int id;
  final int hour;
  final int minute;
  final int days;
  final bool enabled;
  final String label;

  /// Null is the phone's default alarm sound; else [silent] or a content URI.
  final String? sound;
  final String soundName;
  final bool vibrate;
  final int snoozeMinutes;
  final DateTime? snoozedUntil;
  final DateTime? skipUntil;

  /// Null while it is off.
  final DateTime? nextAt;

  bool on(int day) => days >> day & 1 == 1;

  String get time => '${'$hour'.padLeft(2, '0')}:${'$minute'.padLeft(2, '0')}';

  String get repeat => switch (days) {
    0 => 'Once',
    0x7f => 'Every day',
    0x1f => 'Weekdays',
    0x60 => 'Weekends',
    _ => [
      for (final (day, name) in dayNames.indexed)
        if (on(day)) name,
    ].join(', '),
  };

  String get soundText => switch (sound) {
    null => 'Default',
    silent => 'Silent',
    _ => soundName,
  };

  /// What the Android side needs to save it; it plans the times itself.
  Map<String, Object?> toJson() => {
    'id': id,
    'hour': hour,
    'minute': minute,
    'days': days,
    'enabled': enabled,
    'label': label,
    'sound': sound,
    'soundName': soundName,
    'vibrate': vibrate,
    'snoozeMinutes': snoozeMinutes,
  };
}

/// `7 h 5 min`, `2 days 3 h`: how long until something rings, in whole minutes.
String untilText(Duration left) {
  final minutes = (left.inSeconds / 60).ceil();
  if (minutes <= 1) return 'less than a minute';
  final hours = minutes ~/ 60;
  final days = hours ~/ 24;
  final parts = days > 0
      ? [(days, days == 1 ? 'day' : 'days'), (hours % 24, 'h')]
      : [(hours, 'h'), (minutes % 60, 'min')];
  return [
    for (final (count, unit) in parts)
      if (count > 0) '$count $unit',
  ].join(' ');
}
