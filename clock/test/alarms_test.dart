import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuhy_clock/src/clock_channel.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

void main() {
  late FakePhone phone;
  setUp(() => phone = FakePhone());

  testClock('sets a new alarm with days, label, sound and snooze', (tester) async {
    phone.notifies = false;
    await tester.open();
    expect(find.byType(NavigationBar), findsNothing);
    await tester.send();
    expect(find.text('No alarms'), findsOneWidget);

    await tester.click(find.byTooltip('New alarm'));
    // The time picker opens by itself, at the present time.
    await tester.click(find.byTooltip('Switch to text input mode'));
    final fields = find.descendant(of: find.byType(TimePickerDialog), matching: find.byType(TextField));
    await tester.enterText(fields.first, '6');
    await tester.enterText(fields.last, '45');
    await tester.click(find.text('OK'));
    expect(find.text('06:45'), findsOneWidget);
    expect(find.text('Once'), findsOneWidget);
    // The time is a card to press, not a button with words ten times their size.
    expect(find.widgetWithText(AppCard, '06:45'), findsOneWidget);

    await tester.click(find.text('Mon'));
    await tester.click(find.text('Sun'));
    await tester.click(find.text('Sun'));
    await tester.click(find.text('Tue'));
    expect(find.text('Mon, Tue'), findsOneWidget);
    await tester.enterText(find.byType(TextField), ' Work ');

    await tester.click(find.text('Sound'));
    expect(phone.calls.last, 'pickSound {sound: null}');
    expect(find.text('Default'), findsOneWidget);
    phone.picked = {'sound': 'silent', 'name': ''};
    await tester.click(find.text('Sound'));
    expect(find.text('Silent'), findsOneWidget);
    phone.picked = {'sound': 'content://birds', 'name': 'Birds'};
    await tester.click(find.text('Sound'));
    expect(find.text('Birds'), findsOneWidget);

    await tester.click(find.text('Vibrate'));
    await tester.click(find.text('10 min'));
    await tester.click(find.text('5 min').last);
    await tester.click(find.text('Save'));
    expect(phone.saved, {
      'id': 0,
      'hour': 6,
      'minute': 45,
      'days': 3,
      'enabled': true,
      'label': 'Work',
      'sound': 'content://birds',
      'soundName': 'Birds',
      'vibrate': false,
      'snoozeMinutes': 5,
    });
    expect(phone.calls, contains('request'));
    expect(find.text('Rings in 7 h 5 min'), findsOneWidget);
  });

  testClock('shows, edits, switches, skips and deletes alarms', (tester) async {
    await tester.open();
    await tester.send(
      alarms: [
        alarm(days: 0x1f, label: 'Work', nextAt: start.add(const Duration(hours: 21, minutes: 35))),
        alarm(id: 2, hour: 9, enabled: false),
        alarm(
          id: 3,
          hour: 9,
          minute: 20,
          days: 0x7f,
          snoozedUntil: start.add(const Duration(minutes: 5)),
          nextAt: start.add(const Duration(minutes: 5)),
        ),
        alarm(
          id: 4,
          hour: 12,
          minute: 0,
          days: 0x7f,
          skipUntil: start.add(const Duration(minutes: 150)),
          nextAt: start.add(const Duration(days: 1, minutes: 150)),
        ),
      ],
    );
    expect(find.text('Work · Weekdays · in 21 h 35 min'), findsOneWidget);
    expect(find.text('Once'), findsOneWidget);
    expect(find.text('Every day · snoozed until 09:35 · in 5 min'), findsOneWidget);
    expect(find.text('Every day · next one skipped · in 1 day 2 h'), findsOneWidget);
    await tester.pump(const Duration(minutes: 1));
    expect(find.text('Every day · snoozed until 09:35 · in 4 min'), findsOneWidget);

    await tester.click(find.byType(Switch).first);
    expect(phone.calls.last, 'switchAlarm {id: 1, on: false}');

    await tester.click(find.byTooltip('Actions for 09:05'));
    expect(find.text('Skip the next one'), findsNothing);
    await tester.click(find.text('Delete'));
    expect(find.text('Delete the 09:05 alarm?'), findsOneWidget);
    await tester.click(find.text('Cancel'));
    expect(phone.calls.last, startsWith('switchAlarm'));

    await tester.click(find.byTooltip('Actions for 07:05'));
    await tester.click(find.text('Skip the next one'));
    expect(phone.calls.last, 'skipAlarm {id: 1}');
    await tester.click(find.byTooltip('Actions for 07:05'));
    await tester.click(find.text('Delete'));
    await tester.click(find.text('Delete').last);
    expect(phone.calls.last, 'deleteAlarm {id: 1}');

    await tester.click(find.text('07:05'));
    expect(find.text('Edit alarm'), findsOneWidget);
    await tester.click(find.text('07:05'));
    await tester.click(find.text('Cancel'));
    await tester.click(find.text('Save'));
    expect(phone.saved, containsPair('id', 1));
    expect(phone.saved, containsPair('days', 0x1f));

    final saves = phone.calls.length;
    await tester.click(find.text('07:05'));
    await tester.click(find.byType(BackButton));
    expect(phone.calls, hasLength(saves));
  });

  testClock('says when Android would keep an alarm out of sight', (tester) async {
    phone
      ..notifies = false
      ..coversLockScreen = false;
    await tester.open();
    await tester.send(alarms: [alarm(nextAt: start.add(const Duration(hours: 1)))]);
    expect(find.textContaining('Notifications are off'), findsOneWidget);
    await tester.click(find.text('Allow'));
    expect(phone.calls.last, 'openAppSettings');

    phone.notifies = true;
    await tester.sleepAndWake();
    expect(find.textContaining('may not open over the lock screen'), findsOneWidget);
    await tester.click(find.text('Allow'));
    expect(phone.calls.last, 'coverLockScreenSettings');

    phone.coversLockScreen = true;
    await tester.sleepAndWake();
    expect(find.text('Allow'), findsNothing);
  });

  testClock('rings in the open app until it is stopped', (tester) async {
    await tester.open();
    await tester.send(
      alarms: [alarm()],
      ringing: [ring(label: 'Work')],
    );
    expect(find.text('Alarm'), findsOneWidget);
    expect(find.text('Work'), findsOneWidget);
    expect(find.text('09:30'), findsOneWidget);
    for (final label in ['Snooze 10 min', 'Stop']) {
      expect(tester.contrast(label), greaterThan(4.5), reason: '$label has to be readable half asleep');
    }
    await tester.click(find.text('Snooze 10 min'));
    expect(phone.calls.last, 'later');
    await tester.click(find.text('Stop'));
    expect(phone.calls.last, 'stop');
    await tester.send(alarms: [alarm()]);
    expect(find.text('Alarms'), findsWidgets);
  });

  testClock('rings over the lock screen with nothing else of the app', (tester) async {
    await tester.open(args: ['ring']);
    expect(find.text('Stop'), findsNothing);
    await tester.send(ringing: [ring(snooze: 0, label: 'Eggs')]);
    expect(find.text('Time is up'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    expect(find.textContaining(RegExp(r'^\+00:0[56]$')), findsOneWidget);
    await tester.click(find.text('+1 minute'));
    expect(phone.calls, ['later']);
    await tester.send();
    expect(find.text('Stop'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testClock('turns to the page Android asks for', (tester) async {
    await tester.open(args: ['timers']);
    await tester.send();
    expect(find.text('00h 00m 00s'), findsOneWidget);
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      ClockChannel.methods.name,
      ClockChannel.methods.codec.encodeMethodCall(const MethodCall('show', 'alarms')),
      null,
    );
    await tester.settle();
    expect(find.text('No alarms'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
