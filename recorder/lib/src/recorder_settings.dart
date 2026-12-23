import 'package:flutter/foundation.dart';
import 'package:kuhy_recorder/src/recording.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// How much room a minute of sound takes.
enum Quality {
  small('Small files', 32000),
  standard('Standard', 96000),
  high('High', 192000);

  new(this.label, this.bitRate);

  final String label;
  final int bitRate;

  /// `Standard (0.7 MB a minute)`.
  String get description => '$label (${(bitRate * 60 / 8 / 1024 / 1024).toStringAsFixed(1)} MB a minute)';
}

/// The choices kept between runs.
class RecorderSettings extends ChangeNotifier {
  new(this._prefs);

  final SharedPreferences _prefs;

  Quality get quality => Quality.values.byName(_prefs.getString('quality') ?? Quality.standard.name);
  RecordingOrder get order =>
      RecordingOrder.values.byName(_prefs.getString('order') ?? RecordingOrder.newest.name);

  set quality(Quality value) => _set('quality', value.name);
  set order(RecordingOrder value) => _set('order', value.name);

  void _set(String key, String value) {
    _prefs.setString(key, value).ignore();
    notifyListeners();
  }
}
