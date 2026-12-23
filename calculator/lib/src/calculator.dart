import 'package:flutter/foundation.dart';
import 'package:kuhy_calculator/src/engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One finished sum.
class HistoryEntry {
  const new(this.expression, this.result);

  final String expression;
  final String result;
}

const _operators = '+−×÷^';
const _historyLimit = 200;

/// The keypad's state: the line being typed, its cursor, the last answer and the history.
class Calculator extends ChangeNotifier {
  new(this._prefs)
    : _degrees = _prefs.getBool('degrees') ?? true,
      _history = [
        for (final line in _prefs.getStringList('history') ?? const <String>[])
          HistoryEntry(line.split('=').first, line.split('=').last),
      ];

  final SharedPreferences _prefs;
  final List<HistoryEntry> _history;
  bool _degrees;
  String _text = '';
  int _cursor = 0;
  String? _error;
  Value? _answer;
  String _answerText = '';

  /// True right after `=`, when a digit starts a new sum instead of growing the result.
  bool _finished = false;

  String get text => _text;
  int get cursor => _cursor;
  String? get error => _error;
  bool get degrees => _degrees;

  /// Newest first.
  List<HistoryEntry> get history => _history.reversed.toList();

  /// The result so far, or null while there is nothing more to say than what is typed.
  String? get preview {
    if (_finished || !_isSum) return null;
    try {
      return _evaluate().format();
    } on CalcError {
      return null;
    }
  }

  /// Whether there is more than a bare number to work out.
  bool get _isSum => RegExp(r'[^\d.]').hasMatch(_text);

  Value _evaluate() => evaluate(_text, degrees: _degrees, answer: _answer, answerText: _answerText);

  void moveCursor(int position) {
    _cursor = position.clamp(0, _text.length);
    _finished = false;
  }

  /// Types [key] at the cursor.
  void type(String key) {
    final operator = _operators.contains(key[0]);
    if (_finished && !operator && key != '!' && key != '%') _set('', 0);
    final before = _text.substring(0, _cursor);
    final after = _text.substring(_cursor);
    if (key == '.' && RegExp(r'\.\d*$').hasMatch(before)) return;
    if (operator) {
      _typeOperator(key, before, after);
    } else {
      _set('$before$key$after', _cursor + key.length);
    }
  }

  /// [key] is an operator, or one with its right side such as `^2`.
  void _typeOperator(String key, String before, String after) {
    var kept = before;
    // A minus may follow × ÷ ^ as a sign; any other operator replaces the one before it.
    while (kept.isNotEmpty && _operators.contains(kept[kept.length - 1])) {
      if (key == '−' && '×÷^'.contains(kept[kept.length - 1])) break;
      kept = kept.substring(0, kept.length - 1);
    }
    if (key != '−' && (kept.isEmpty || kept.endsWith('('))) return;
    _set('$kept$key$after', kept.length + key.length);
  }

  /// `(` or `)`, whichever the line needs at the cursor.
  void typeBracket() {
    final before = _finished ? '' : _text.substring(0, _cursor);
    final open = '('.allMatches(before).length - ')'.allMatches(before).length;
    final complete = RegExp(r'[\d.)πe!%]$').hasMatch(before);
    type(open > 0 && complete ? ')' : '(');
  }

  void backspace() {
    if (_cursor == 0) return;
    final before = _text.substring(0, _cursor);
    var length = 1;
    for (final name in functionNames) {
      if (before.endsWith('$name(')) {
        length = name.length + 1;
        break;
      }
    }
    final kept = before.substring(0, before.length - length);
    _set(kept + _text.substring(_cursor), kept.length);
  }

  void clear() => _set('', 0);

  void toggleDegrees() {
    _degrees = !_degrees;
    _prefs.setBool('degrees', _degrees).ignore();
    notifyListeners();
  }

  void equals() {
    if (_finished || !_isSum) return;
    try {
      final value = _evaluate();
      final result = value.format();
      _history.add(HistoryEntry(_text, result));
      if (_history.length > _historyLimit) _history.removeAt(0);
      _saveHistory();
      _answer = value;
      _answerText = result;
      _set(result, result.length);
      _finished = true;
    } on CalcError catch (e) {
      _error = e.message;
      notifyListeners();
    }
  }

  void clearHistory() {
    _history.clear();
    _saveHistory();
    notifyListeners();
  }

  void _saveHistory() =>
      _prefs.setStringList('history', [for (final e in _history) '${e.expression}=${e.result}']).ignore();

  void _set(String text, int cursor) {
    _text = text;
    _cursor = cursor;
    _error = null;
    _finished = false;
    notifyListeners();
  }
}
