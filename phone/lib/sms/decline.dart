import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/sms/open.dart';
import 'package:suite_phone/sms/relay/relay_android.dart';
import 'package:suite_phone/sms/sms.dart';
import 'package:suite_phone/sms/text_dialog.dart';

/// Lets the user pick an answer to a call, sends it and declines the call.
///
/// The answer goes first: the call window, and this code with it, may be gone
/// as soon as the call is. When it cannot be sent the user decides whether the
/// caller is turned away without a word.
Future<void> declineWithText(
  BuildContext context,
  Sms sms,
  String number, {
  required VoidCallback decline,
}) async {
  await sms.prepare();
  if (!context.mounted) return;
  final picked = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!sms.access.canWrite)
              const ListTile(
                title: Text(
                  'Your messages app opens with the text. Send it there.',
                ),
              ),
            for (final answer in sms.prefs.answers)
              ListTile(
                leading: const Icon(Icons.reply),
                title: Text(answer),
                onTap: () => Navigator.pop(context, answer),
              ),
            ListTile(
              leading: const Icon(Icons.edit),
              title: const Text('Write your own'),
              onTap: () => Navigator.pop(context, ''),
            ),
          ],
        ),
      ),
    ),
  );
  if (picked == null || !context.mounted) return;
  final text = picked.isNotEmpty
      ? picked
      : await askForText(context, title: 'Your answer', action: 'Send');
  if (text == null || !context.mounted) return;
  var declines = true;
  try {
    await _send(sms, number, text);
  } on PlatformException catch (e) {
    if (!context.mounted) return;
    declines = await _declinesAnyway(context, e.message ?? 'Try again.');
  }
  // The caller may have hung up by now, and the call window is gone.
  if (declines && context.mounted) decline();
}

Future<void> _send(Sms sms, String number, String text) async {
  if (!sms.access.canWrite) {
    await openInOtherApp(sms, [number], text);
    return;
  }
  if (sms.access.linked) {
    try {
      await sms.relay.send(numbers: [number], text: text);
    } on PlatformException catch (e) {
      if (!plainInstead(e.code)) rethrow;
      // The caller does not wait until Google Messages is back.
      await sms.outgoing.sendPlain([number], text);
    }
    return;
  }
  await sms.outgoing.send(
    threadId: await sms.android.threadFor([number]),
    numbers: [number],
    text: text,
  );
}

Future<bool> _declinesAnyway(BuildContext context, String reason) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Answer not sent'),
        content: Text(reason),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Back to the call'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Decline anyway'),
          ),
        ],
      ),
    ) ??
    false;
