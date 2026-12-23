import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:suite_phone/sms/sms_android.dart';

const defaultAnswers = [
  "Can't talk now. What's up?",
  "I'll call you right back.",
  "I'll call you later.",
  "Can't talk now. Call me later?",
];

/// The settings of Messages, and what is kept for each conversation.
class SmsPrefs extends ChangeNotifier {
  new(this._android);

  final SmsAndroid _android;
  var _values = <String, String>{};

  Future<void> load() async {
    _values = {...await _android.prefs()};
    notifyListeners();
  }

  Future<void> _set(String key, String? value) async {
    if (_values[key] == value) return;
    if (value == null) {
      _values.remove(key);
    } else {
      _values[key] = value;
    }
    notifyListeners();
    await _android.setPref(key, value);
  }

  bool _is(String key) => _values[key] == '1';

  Future<void> _turn(String key, {required bool on}) =>
      _set(key, on ? '1' : null);

  bool isPinned(int threadId) => _is('pinned.$threadId');
  Future<void> pin(int threadId, {required bool on}) =>
      _turn('pinned.$threadId', on: on);

  bool isMuted(int threadId) => _is('muted.$threadId');
  Future<void> mute(int threadId, {required bool on}) =>
      _turn('muted.$threadId', on: on);

  /// Text typed but not sent yet.
  String draft(int threadId) => _values['draft.$threadId'] ?? '';
  Future<void> setDraft(int threadId, String text) =>
      _set('draft.$threadId', text.trim().isEmpty ? null : text);

  /// The SIM chosen for this conversation.
  int? sim(int threadId) => int.tryParse(_values['sim.$threadId'] ?? '');
  Future<void> setSim(int threadId, int simId) =>
      _set('sim.$threadId', '$simId');

  bool get deliveryReports => _is('delivery_reports');
  Future<void> setDeliveryReports({required bool on}) =>
      _turn('delivery_reports', on: on);

  /// Whether a group gets one SMS per person instead of an MMS to all.
  bool get groupAsSms => _is('group_sms');
  Future<void> setGroupAsSms({required bool on}) => _turn('group_sms', on: on);

  /// Offered when a call is declined with a message.
  List<String> get answers => _values['answers'] == null
      ? defaultAnswers
      : (jsonDecode(_values['answers']!) as List<Object?>).cast();
  Future<void> setAnswers(List<String> answers) => _set(
    'answers',
    listEquals(answers, defaultAnswers) ? null : jsonEncode(answers),
  );

  /// Drops everything kept for a deleted conversation.
  Future<void> forget(int threadId) async {
    final keys = _values.keys
        .where((key) => key.endsWith('.$threadId'))
        .toList();
    for (final key in keys) {
      await _set(key, null);
    }
  }
}
