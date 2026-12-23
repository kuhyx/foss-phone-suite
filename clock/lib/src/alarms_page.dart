import 'package:clock/clock.dart';
import 'package:design_system/design_system.dart';
import 'package:kuhy_clock/src/access.dart';
import 'package:kuhy_clock/src/alarm.dart';
import 'package:kuhy_clock/src/alarm_editor.dart';
import 'package:kuhy_clock/src/clock_channel.dart';
import 'package:kuhy_clock/src/ticking.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_kit/suite_kit.dart';

class AlarmsPage extends StatelessWidget {
  const new({required this.alarms, required this.channel, required this.access, super.key});

  final List<Alarm> alarms;
  final ClockChannel channel;
  final Access access;

  Future<void> _edit(BuildContext context, [Alarm? alarm]) async {
    final edited = await Navigator.of(context).push<Alarm>(
      MaterialPageRoute(
        builder: (_) => AlarmEditor(alarm: alarm, channel: channel),
      ),
    );
    if (edited == null) return;
    await access.ask();
    final next = await channel.saveAlarm(edited);
    if (context.mounted) showToast(context, 'Rings in ${untilText(next.difference(clock.now()))}');
  }

  Future<void> _delete(BuildContext context, Alarm alarm) async {
    final sure = await confirmDestructive(
      context,
      title: 'Delete the ${alarm.time} alarm?',
      message: alarm.label.isEmpty ? alarm.repeat : alarm.label,
    );
    if (sure) await channel.deleteAlarm(alarm.id);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Alarms'),
      actions: const [AboutButton(appName: 'Clock')],
    ),
    floatingActionButton: FloatingActionButton(
      tooltip: 'New alarm',
      onPressed: () => _edit(context),
      child: const Icon(Icons.add),
    ),
    body: alarms.isEmpty
        ? const EmptyState(icon: Icons.alarm, title: 'No alarms', message: 'Tap + to set one.')
        : Ticking(
            builder: (context, now) => ListView(
              // Room to scroll the last switch out from under the button.
              padding: const EdgeInsets.only(bottom: 88),
              children: [
                AccessCard(access: access),
                for (final alarm in alarms) _tile(context, alarm, now),
              ],
            ),
          ),
  );

  Widget _tile(BuildContext context, Alarm alarm, DateTime now) {
    final theme = Theme.of(context);
    final snoozed = alarm.snoozedUntil;
    final next = alarm.nextAt;
    return ListTile(
      key: ValueKey(alarm.id),
      onTap: () => _edit(context, alarm),
      title: Text(
        alarm.time,
        style: theme.textTheme.displaySmall?.copyWith(color: alarm.enabled ? null : theme.disabledColor),
      ),
      subtitle: Text(
        [
          if (alarm.label.isNotEmpty) alarm.label,
          alarm.repeat,
          if (snoozed != null && snoozed.isAfter(now)) 'snoozed until ${formatTime(snoozed)}',
          if (alarm.skipUntil?.isAfter(now) ?? false) 'next one skipped',
          if (next != null) 'in ${untilText(next.difference(now))}',
        ].join(' · '),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Switch(
            value: alarm.enabled,
            onChanged: (on) => channel.switchAlarm(alarm.id, on: on),
          ),
          PopupMenuButton<VoidCallback>(
            tooltip: 'Actions for ${alarm.time}',
            onSelected: (action) => action(),
            itemBuilder: (_) => [
              if (alarm.enabled && alarm.days != 0)
                PopupMenuItem(
                  value: () => channel.skipAlarm(alarm.id),
                  child: const Text('Skip the next one'),
                ),
              PopupMenuItem(value: () => _delete(context, alarm), child: const Text('Delete')),
            ],
          ),
        ],
      ),
    );
  }
}
