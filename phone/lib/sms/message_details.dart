import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/sms/message.dart';
import 'package:suite_phone/sms/message_words.dart';
import 'package:suite_phone/sms/sms.dart';

/// Shows everything known about [message]. [numbers] are the others in the
/// conversation, because a stored MMS does not always name them.
Future<void> showDetails(
  BuildContext context,
  Sms sms,
  Message message,
  List<String> numbers,
) async {
  final sims = await sms.android.sims();
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: const Text('Message details'),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.sm,
        children: [
          for (final (label, value) in _details(
            context,
            sms,
            message,
            numbers,
            sims.length < 2
                ? null
                : sims
                      .where((sim) => sim.id == message.simId)
                      .firstOrNull
                      ?.label,
          ))
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '$label: ',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  TextSpan(text: value),
                ],
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}

List<(String, String)> _details(
  BuildContext context,
  Sms sms,
  Message message,
  List<String> numbers,
  String? sim,
) {
  final Message(:mine, :copies, :sentDate) = message;
  String when(DateTime time) => dayAndTime(context, time, sms.store.now());
  String who(String number) {
    final name = sms.people.nameOf(number);
    return name == number || number.isEmpty ? name : '$name ($number)';
  }

  final others = mine || message.number.isEmpty ? numbers : [message.number];
  return [
    (
      'Type',
      switch (message) {
        Message(isRcs: true) => 'Chat message (RCS)',
        Message(isMms: true) => 'Multimedia message (MMS)',
        _ => 'Text message (SMS)',
      },
    ),
    if (message.subject.isNotEmpty) ('Subject', message.subject),
    (mine ? 'To' : 'From', others.map(who).join(', ')),
    if (sentDate != null) ('Sent', when(sentDate)),
    (mine ? 'Sent' : 'Received', when(message.date)),
    if (mine && copies.length == 1)
      ('State', outcomeOf(message, sms.people.nameOf))
    else if (mine)
      for (final copy in copies)
        (sms.people.nameOf(copy.number), stateNames[copy.state]!),
    if (sim != null) ('SIM', sim),
    if (message.size > 0) ('Size', sizeName(message.size)),
  ];
}
