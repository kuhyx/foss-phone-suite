import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/attempt.dart';
import 'package:suite_phone/sms/sms.dart';

/// Deletes a whole conversation after asking. Returns whether it is gone.
Future<bool> deleteThread(BuildContext context, Sms sms, int threadId) async {
  final numbers = await sms.numbersOf(threadId);
  if (!context.mounted) return false;
  final sure = await confirmDestructive(
    context,
    title: 'Delete?',
    message: numbers.map(sms.people.nameOf).join(', '),
  );
  if (!sure || !context.mounted) return false;
  final gone = await attempt(
    context,
    'Delete',
    () => sms.edits.deleteThreads([threadId]),
  );
  // So that the list below does not show it for a moment.
  if (gone) await sms.refresh();
  return gone;
}
