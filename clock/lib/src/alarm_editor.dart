import 'dart:async';

import 'package:clock/clock.dart';
import 'package:design_system/design_system.dart';
import 'package:kuhy_clock/src/alarm.dart';
import 'package:kuhy_clock/src/clock_channel.dart';
import 'package:material_ui/material_ui.dart';

/// Edits [alarm], or a new one; pops with it when it is to be saved.
class AlarmEditor extends StatefulWidget {
  const new({required this.alarm, required this.channel, super.key});

  final Alarm? alarm;
  final ClockChannel channel;

  @override
  State<AlarmEditor> createState() => _AlarmEditorState();
}

class _AlarmEditorState extends State<AlarmEditor> {
  static const _snoozes = [1, 3, 5, 10, 15, 20, 30];

  late final Alarm _from = widget.alarm ?? Alarm(hour: clock.now().hour, minute: clock.now().minute);
  late final _label = TextEditingController(text: _from.label);
  late TimeOfDay _time = TimeOfDay(hour: _from.hour, minute: _from.minute);
  late int _days = _from.days;
  late String? _sound = _from.sound;
  late String _soundName = _from.soundName;
  late bool _vibrate = _from.vibrate;
  late int _snooze = _from.snoozeMinutes;

  /// The alarm as it stands on the screen.
  Alarm get _edited => Alarm(
    id: _from.id,
    hour: _time.hour,
    minute: _time.minute,
    days: _days,
    label: _label.text.trim(),
    sound: _sound,
    soundName: _soundName,
    vibrate: _vibrate,
    snoozeMinutes: _snooze,
  );

  @override
  void initState() {
    super.initState();
    if (widget.alarm == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_pickTime()));
    }
  }

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _time,
      builder: (context, child) =>
          MediaQuery(data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true), child: child!),
    );
    if (picked != null && mounted) setState(() => _time = picked);
  }

  Future<void> _pickSound() async {
    final picked = await widget.channel.pickSound(_sound);
    if (picked == null || !mounted) return;
    setState(() {
      _sound = picked.sound;
      _soundName = picked.name;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.alarm == null ? 'New alarm' : 'Edit alarm')),
    bottomNavigationBar: SafeArea(
      minimum: const EdgeInsets.all(AppSpacing.md),
      child: FilledButton(onPressed: () => Navigator.of(context).pop(_edited), child: const Text('Save')),
    ),
    body: ListView(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      children: [
        Center(
          // one-look: the alarm's time in large digits, tap to change it
          child: AppCard(
            onTap: _pickTime,
            child: Text(_edited.time, style: Theme.of(context).textTheme.displayLarge),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: AppSpacing.sm,
            children: [
              for (final (day, name) in dayNames.indexed)
                FilterChip(
                  label: Text(name),
                  showCheckmark: false,
                  selected: _edited.on(day),
                  onSelected: (_) => setState(() => _days ^= 1 << day),
                ),
            ],
          ),
        ),
        Center(child: Text(_edited.repeat)),
        Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: TextField(
            controller: _label,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Label'),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.music_note),
          title: const Text('Sound'),
          subtitle: Text(_edited.soundText),
          onTap: _pickSound,
        ),
        SwitchListTile(
          secondary: const Icon(Icons.vibration),
          title: const Text('Vibrate'),
          value: _vibrate,
          onChanged: (on) => setState(() => _vibrate = on),
        ),
        ListTile(
          leading: const Icon(Icons.snooze),
          title: const Text('Snooze for'),
          trailing: IntrinsicWidth(
            child: DropdownButtonFormField(
              initialValue: _snooze,
              items: [
                for (final minutes in _snoozes) DropdownMenuItem(value: minutes, child: Text('$minutes min')),
              ],
              onChanged: (minutes) => setState(() => _snooze = minutes!),
            ),
          ),
        ),
      ],
    ),
  );
}
