import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suite_kit/suite_kit.dart';

/// A stopwatch that keeps running while the app is closed: it stores when it started, not a count.
class StopwatchModel extends ChangeNotifier {
  new(this._prefs);

  static const _startedAt = 'stopwatch.startedAt';
  static const _before = 'stopwatch.before';
  static const _laps = 'stopwatch.laps';

  final SharedPreferences _prefs;

  bool get running => _prefs.containsKey(_startedAt);

  Duration get elapsed {
    final startedAt = _prefs.getInt(_startedAt);
    final now = clock.now().millisecondsSinceEpoch;
    return Duration(milliseconds: (_prefs.getInt(_before) ?? 0) + now - (startedAt ?? now));
  }

  /// The total at the end of each lap, first to last.
  List<Duration> get totals => [
    for (final total in _prefs.getStringList(_laps) ?? const <String>[])
      Duration(milliseconds: int.parse(total)),
  ];

  void start() => _save(() => _prefs.setInt(_startedAt, clock.now().millisecondsSinceEpoch));

  void pause() => _save(() {
    _prefs.setInt(_before, elapsed.inMilliseconds).ignore();
    return _prefs.remove(_startedAt);
  });

  void lap() => _save(
    () => _prefs.setStringList(_laps, [
      for (final total in [...totals, elapsed]) '${total.inMilliseconds}',
    ]),
  );

  void reset() => _save(() {
    _prefs.remove(_before).ignore();
    return _prefs.remove(_laps);
  });

  /// The preferences answer from memory at once, whenever the disk has them.
  void _save(Future<bool> Function() write) {
    write().ignore();
    notifyListeners();
  }
}

/// `01:02.34`, or `1:01:02.34` from an hour on.
String formatStopwatch(Duration d) =>
    '${formatDuration(d)}.${(d.inMilliseconds % 1000 ~/ 10).toString().padLeft(2, '0')}';

/// One lap: its number, its own time and the total when it ended.
typedef Lap = ({int number, Duration time, Duration total});

/// The laps that end at [totals], last one first.
List<Lap> lapsOf(List<Duration> totals) => [
  for (var i = totals.length - 1; i >= 0; i--)
    (number: i + 1, time: totals[i] - (i == 0 ? Duration.zero : totals[i - 1]), total: totals[i]),
];
