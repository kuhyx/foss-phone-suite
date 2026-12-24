import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:kuhy_diagnostics/src/check.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Which checks run when the user starts them together; everything until told otherwise.
class Plan extends ChangeNotifier {
  new(this._prefs);

  static const _loud = 'include_loud';
  static const _handsOn = 'include_hands_on';

  final SharedPreferences _prefs;

  bool get loud => _prefs.getBool(_loud) ?? true;
  set loud(bool include) => _set(_loud, include);

  bool get handsOn => _prefs.getBool(_handsOn) ?? true;
  set handsOn(bool include) => _set(_handsOn, include);

  bool includes(Check check) => (loud || !check.loud) && (handsOn || !check.handsOn);

  void _set(String key, bool include) {
    unawaited(_prefs.setBool(key, include));
    notifyListeners();
  }
}
