import 'package:flutter/foundation.dart';
import 'package:kuhy_files/src/entry.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// How lists are shown; kept between runs.
class ViewSettings extends ChangeNotifier {
  new(this._prefs);

  final SharedPreferences _prefs;

  SortBy get sortBy => SortBy.values.byName(_prefs.getString('sortBy') ?? SortBy.name.name);
  bool get ascending => _prefs.getBool('ascending') ?? true;
  bool get showHidden => _prefs.getBool('showHidden') ?? false;
  bool get grid => _prefs.getBool('grid') ?? false;

  /// Sorts by [by]; choosing the same one again turns the order round.
  void sort(SortBy by) {
    final ascending = by == sortBy ? !this.ascending : by == SortBy.name;
    _prefs.setString('sortBy', by.name).ignore();
    _set('ascending', value: ascending);
  }

  void toggleHidden() => _set('showHidden', value: !showHidden);

  void toggleGrid() => _set('grid', value: !grid);

  void _set(String key, {required bool value}) {
    _prefs.setBool(key, value).ignore();
    notifyListeners();
  }
}
