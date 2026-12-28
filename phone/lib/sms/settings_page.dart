import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/sms/access_notes.dart';
import 'package:suite_phone/sms/relay/link_page.dart';
import 'package:suite_phone/sms/sms.dart';
import 'package:suite_phone/sms/text_dialog.dart';

class SmsSettingsPage extends StatelessWidget {
  const new({required this.sms, super.key});

  final Sms sms;

  Future<void> _edit(BuildContext context, int? index) async {
    final answers = [...sms.prefs.answers];
    final text = await askForText(
      context,
      title: 'Quick answer',
      action: 'Save',
      text: index == null ? '' : answers[index],
    );
    if (text == null) return;
    index == null ? answers.add(text) : answers[index] = text;
    await sms.prefs.setAnswers(answers);
  }

  /// How this app sends and announces messages.
  List<Widget> _sending() => [
    SwitchListTile(
      title: const Text('Delivery reports'),
      subtitle: const Text(
        'Shows when a text reached the phone. Some operators charge '
        'for it.',
      ),
      value: sms.prefs.deliveryReports,
      onChanged: (on) => sms.prefs.setDeliveryReports(on: on),
    ),
    SwitchListTile(
      title: const Text('Groups by separate SMS'),
      subtitle: const Text(
        'Everyone gets the text alone and answers only you. Turned '
        'off, a group gets one MMS and everyone sees all answers.',
      ),
      value: sms.prefs.groupAsSms,
      onChanged: (on) => sms.prefs.setGroupAsSms(on: on),
    ),
    ListTile(
      title: const Text('Notifications'),
      subtitle: const Text('Sound and look, in the system settings'),
      trailing: const Icon(Icons.open_in_new),
      onTap: sms.services.android.openAppSettings,
    ),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Message settings')),
    body: ListenableBuilder(
      listenable: Listenable.merge([sms.prefs, sms.access]),
      builder: (context, _) {
        final prefs = sms.prefs;
        final answers = prefs.answers;
        return ListView(
          padding: EdgeInsets.only(
            bottom: MediaQuery.paddingOf(context).bottom + AppSpacing.lg,
          ),
          children: [
            if (!sms.access.canWrite) RoleNote(sms: sms),
            // Google Messages has its own of these.
            if (!sms.access.linked) ..._sending(),
            ListTile(
              title: const Text('RCS chats'),
              subtitle: Text(
                sms.access.paired
                    ? 'Linked to Google Messages'
                    : 'Through Google Messages, not linked',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => LinkPage(sms: sms)),
              ),
            ),
            SectionHeader(
              'Quick answers to a call',
              padding: SectionHeader.defaultPadding,
              action: IconButton(
                tooltip: 'Add an answer',
                onPressed: () => _edit(context, null),
                icon: const Icon(Icons.add),
              ),
            ),
            for (final (i, answer) in answers.indexed)
              ListTile(
                title: Text(answer),
                onTap: () => _edit(context, i),
                trailing: IconButton(
                  tooltip: 'Remove "$answer"',
                  onPressed: () =>
                      unawaited(prefs.setAnswers([...answers]..removeAt(i))),
                  icon: const Icon(Icons.delete_outline),
                ),
              ),
          ],
        );
      },
    ),
  );
}
