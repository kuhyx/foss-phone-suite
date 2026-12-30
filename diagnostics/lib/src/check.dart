import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Everything the app tests, in the order it runs: first what needs no hands.
enum Check {
  battery('Battery', Icons.battery_std),
  storage('Storage', Icons.sd_storage),
  accelerometer('Motion', Icons.screen_rotation),
  gyroscope('Gyroscope', Icons.threesixty),
  compass('Compass', Icons.explore_outlined),
  barometer('Barometer', Icons.speed),
  vibration('Vibration', Icons.vibration),
  speakers('Speakers', Icons.volume_up),
  wifi('Wi-Fi', Icons.wifi),
  bluetooth('Bluetooth', Icons.bluetooth),
  nfc('NFC', Icons.nfc),
  gps('GPS', Icons.satellite_alt),
  mobile('Mobile', Icons.signal_cellular_alt),
  touch('Touch', Icons.touch_app, 'Paint'),
  fingers('Fingers', Icons.back_hand_outlined, '✋ × 5'),
  display('Display', Icons.palette_outlined, 'Tap'),
  buttons('Buttons', Icons.power_settings_new, 'Press → 🔓'),
  earpiece('Earpiece', Icons.hearing, '👂 Count'),
  microphone('Microphones', Icons.mic, 'Speak → 🔊'),
  light('Proximity', Icons.light_mode_outlined, '💡 ✋ Cover ⬆'),
  flash('Flash', Icons.flashlight_on, '🔄 Count'),
  rearCamera('Camera', Icons.photo_camera_back, '🔍 Aim'),
  frontCamera('Selfie', Icons.photo_camera_front, 'Look'),
  fingerprint('Fingerprint', Icons.fingerprint, 'Touch'),
  charging('Charging', Icons.power, '🔌 Plug');

  new(this.title, this.icon, [this.hint]);

  final String title;
  final IconData icon;

  /// What the user has to do; null when the phone tests itself.
  final String? hint;

  bool get handsOn => hint != null;

  /// Plays through the loudspeakers, so the whole room hears it.
  bool get loud => this == speakers || this == microphone;
}

enum Outcome {
  untested('Untested', Icons.radio_button_unchecked),
  passed('Passed', Icons.check_circle),
  failed('Failed', Icons.error),
  absent('Absent', Icons.remove_circle_outline);

  new(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// How a check ended, and why.
class Result {
  const new(this.outcome, [this.note = '']);

  const new passed([this.note = '']) : outcome = Outcome.passed;
  const new failed([this.note = '']) : outcome = Outcome.failed;
  const new untested([this.note = '']) : outcome = Outcome.untested;
  const new absent() : outcome = Outcome.absent, note = 'None';

  /// Android refused: the part is missing or broken.
  factory refused(PlatformException error) =>
      error.code == 'absent' ? const Result.absent() : Result.failed(error.message ?? error.code);

  /// The user went past the check.
  static const skipped = Result.untested('Skipped');

  final Outcome outcome;
  final String note;
}
