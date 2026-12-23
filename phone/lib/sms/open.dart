import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/attempt.dart';
import 'package:suite_phone/sms/attach.dart';
import 'package:suite_phone/sms/conversation_page.dart';
import 'package:suite_phone/sms/new_message_page.dart';
import 'package:suite_phone/sms/outgoing.dart';
import 'package:suite_phone/sms/sms.dart';
import 'package:suite_phone/sms/sms_android.dart';
import 'package:suite_phone/sms/text/sms_link.dart';

/// Shows a conversation. [text] and [files] are added to its draft, and
/// [around] is the time of a message to show instead of the newest one.
/// With [replace] it takes the place of the current page.
Future<void> openThread(
  BuildContext context,
  Sms sms,
  int threadId,
  List<String> numbers, {
  String text = '',
  List<OutgoingFile> files = const [],
  DateTime? around,
  bool replace = false,
}) async {
  sms.drafts.of(threadId)
    ..addText(text)
    ..addFiles(files);
  if (sms.isOpen(threadId) && around == null) return;
  final route = MaterialPageRoute<void>(
    builder: (_) => ConversationPage(
      sms: sms,
      threadId: threadId,
      numbers: numbers,
      around: around,
    ),
  );
  await (replace
      ? Navigator.pushReplacement(context, route)
      : Navigator.push(context, route));
}

/// Shows the conversation with exactly these people.
Future<void> writeTo(
  BuildContext context,
  Sms sms,
  List<String> numbers, {
  String text = '',
  List<OutgoingFile> files = const [],
  bool replace = false,
}) async {
  if (_isClosed(sms)) {
    if (files.isNotEmpty) return _keepFiles(context);
    await attempt(
      context,
      'open the messages app',
      () => openInOtherApp(sms, numbers, text),
    );
    return;
  }
  int? threadId;
  await attempt(
    context,
    'open the conversation',
    () async => threadId = await sms.android.threadFor(numbers),
  );
  if (threadId == null || !context.mounted) return;
  await openThread(
    context,
    sms,
    threadId!,
    numbers,
    text: text,
    files: files,
    replace: replace,
  );
}

/// Whether conversations are left to the other app.
bool _isClosed(Sms sms) => !sms.access.isDefault && !sms.access.canRead;

/// The other app would get the text without the files.
void _keepFiles(BuildContext context) => showError(
  context,
  'To send files, make Phone your default messages app in the Messages tab '
  'first.',
);

/// Leaves the message to the app Android uses for messages.
Future<void> openInOtherApp(Sms sms, List<String> numbers, String text) {
  final to = numbers.map(Uri.encodeComponent).join(',');
  final body = text.isEmpty ? '' : '?body=${Uri.encodeComponent(text)}';
  return sms.services.android.openUri('sms:$to$body');
}

/// Opens what a link, another app or a notification asked for.
Future<void> openLaunch(BuildContext context, Sms sms, SmsLaunch launch) async {
  // It may come before the tab knows what is allowed, or after that was
  // changed in Android's settings.
  await sms.prepare();
  if (!context.mounted) return;
  final threadId = launch.threadId;
  if (threadId != null) {
    // The tab in front asks for access.
    if (!sms.access.canRead) return;
    final numbers = await sms.numbersOf(threadId);
    // Deleted since it was announced.
    if (sms.inbox.byId(threadId) == null) return;
    if (context.mounted) await openThread(context, sms, threadId, numbers);
    return;
  }
  // Said before the user chooses to whom.
  if (launch.files.isNotEmpty && _isClosed(sms)) return _keepFiles(context);
  final link = parseSmsLink(launch.link);
  final text = launch.text.isEmpty ? link?.body ?? '' : launch.text;
  final files = await describeFiles(context, sms, launch.files);
  if (!context.mounted) return;
  if (link != null && link.numbers.isNotEmpty) {
    await writeTo(context, sms, link.numbers, text: text, files: files);
    return;
  }
  await Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => NewMessagePage(sms: sms, text: text, files: files),
    ),
  );
}
