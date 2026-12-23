import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/attempt.dart';
import 'package:suite_phone/sms/sms.dart';

/// Deletes a whole conversation after asking. Returns whether it is gone.
Future<bool> deleteThread(BuildContext context, Sms sms, int threadId) async {
  final sure = await confirmDestructive(
    context,
    title: 'Delete this conversation?',
    message: 'All its messages are removed from this phone for good.',
  );
  if (!sure || !context.mounted) return false;
  final gone = await attempt(context, 'delete the conversation', () async {
    await sms.store.deleteThreads([threadId]);
    await sms.android.clearNotification(threadId);
    await sms.drafts.forget(threadId);
  });
  // So that the list below does not show it for a moment.
  if (gone) await sms.refresh();
  return gone;
}
