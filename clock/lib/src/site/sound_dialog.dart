import 'package:kuhy_clock/src/alarm.dart';
import 'package:kuhy_clock/src/site/tones.dart';
import 'package:material_ui/material_ui.dart';

/// The browser version's sound picker; [play] lets the user hear a sound. Null when nothing was chosen.
Future<({String? sound, String name})?> chooseSound(
  BuildContext context,
  String? current,
  void Function(String sound) play,
) {
  var chosen = current ?? Tone.beeps.name;
  return showDialog<({String? sound, String name})>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('Sound'),
        contentPadding: const EdgeInsets.symmetric(vertical: 16),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (sound, name) in [
              for (final tone in Tone.values) (tone.name, tone.label),
              (Alarm.silent, 'Silent'),
            ])
              ListTile(
                leading: Icon(sound == chosen ? Icons.radio_button_checked : Icons.radio_button_off),
                title: Text(name),
                selected: sound == chosen,
                onTap: () {
                  setState(() => chosen = sound);
                  play(sound);
                },
              ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
          TextButton(
            onPressed: () =>
                Navigator.of(context).pop((sound: chosen, name: Tone.of(chosen)?.label ?? 'Silent')),
            child: const Text('Choose'),
          ),
        ],
      ),
    ),
  );
}
