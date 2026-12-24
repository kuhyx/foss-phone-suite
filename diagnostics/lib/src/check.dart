import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Everything the app tests, in the order it runs: first what needs no hands.
enum Check {
  battery('Battery', Icons.battery_std),
  storage('Storage', Icons.sd_storage),
  accelerometer('Motion sensor', Icons.screen_rotation),
  gyroscope('Gyroscope', Icons.threesixty),
  compass('Compass', Icons.explore_outlined),
  barometer('Barometer', Icons.speed),
  vibration('Vibration', Icons.vibration),
  speakers('Speakers', Icons.volume_up),
  wifi('Wi-Fi', Icons.wifi),
  bluetooth('Bluetooth', Icons.bluetooth),
  nfc('NFC', Icons.nfc),
  gps('GPS', Icons.satellite_alt),
  mobile('Mobile network', Icons.signal_cellular_alt),
  touch('Touch screen', Icons.touch_app, 'Paint the whole screen with a finger.'),
  fingers('Several fingers', Icons.back_hand_outlined, 'Put five fingers on the screen at once.'),
  display('Display', Icons.palette_outlined, 'The screen fills with one colour. Tap for the next.'),
  buttons(
    'Buttons',
    Icons.power_settings_new,
    'Press each button once. Unlock the phone after the last one.',
  ),
  earpiece('Earpiece', Icons.hearing, 'Hold the phone to your ear as in a call and count the beeps.'),
  microphone('Microphones', Icons.mic, 'Say something for three seconds. The phone plays it back.'),
  light(
    'Light and proximity',
    Icons.light_mode_outlined,
    'In a lit room, lay a hand over the top of the screen, then take it away.',
  ),
  flash('Flash', Icons.flashlight_on, 'Look at the back of the phone and count the flashes.'),
  rearCamera('Rear camera', Icons.photo_camera_back, 'Point it at something with fine detail.'),
  frontCamera('Front camera', Icons.photo_camera_front, 'Look into it.'),
  fingerprint('Fingerprint sensor', Icons.fingerprint, 'Touch the sensor with a finger the phone knows.'),
  charging('Charging port', Icons.power, 'Plug in a charger.');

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
  absent('Not there', Icons.remove_circle_outline);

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
  const new absent() : outcome = Outcome.absent, note = 'This phone has none';

  /// Android refused: the part is missing or broken.
  factory refused(PlatformException error) =>
      error.code == 'absent' ? const Result.absent() : Result.failed(error.message ?? error.code);

  /// The user went past the check.
  static const skipped = Result.untested('Skipped');

  final Outcome outcome;
  final String note;
}
