import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:kuhy_diagnostics/src/check.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// How every check ended last time; kept until the user clears it.
class Results extends ChangeNotifier {
  new(this._prefs) {
    final saved = jsonDecode(_prefs.getString(_key) ?? '{}') as Map<String, Object?>;
    for (final check in Check.values) {
      if (saved[check.name] case [final String outcome, final String note]) {
        _results[check] = Result(Outcome.values.byName(outcome), note);
      }
    }
  }

  static const _key = 'results';

  final SharedPreferences _prefs;
  final Map<Check, Result> _results = {};

  Result operator [](Check check) => _results[check] ?? const Result.untested();

  void operator []=(Check check, Result result) {
    _results[check] = result;
    _save();
  }

  void clear() {
    _results.clear();
    _save();
  }

  bool get isEmpty => _results.isEmpty;

  int count(Outcome outcome) => Check.values.where((check) => this[check].outcome == outcome).length;

  /// What failed or was never tested.
  List<Check> get left => [
    for (final check in Check.values)
      if (this[check].outcome case Outcome.failed || Outcome.untested) check,
  ];

  void _save() {
    final saved = {
      for (final MapEntry(key: check, value: result) in _results.entries)
        check.name: [result.outcome.name, result.note],
    };
    unawaited(_prefs.setString(_key, jsonEncode(saved)));
    notifyListeners();
  }
}
