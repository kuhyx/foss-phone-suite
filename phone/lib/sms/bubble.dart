import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/when.dart';
import 'package:suite_phone/sms/attachment_view.dart';
import 'package:suite_phone/sms/message.dart';
import 'package:suite_phone/sms/message_actions.dart';
import 'package:suite_phone/sms/message_text.dart';
import 'package:suite_phone/sms/message_words.dart';
import 'package:suite_phone/sms/mms_note.dart';
import 'package:suite_phone/sms/text/spans.dart';

/// One message and what became of it.
class Bubble extends StatelessWidget {
  const new({
    required this.message,
    required this.actions,
    this.sender = '',
    this.isHit = false,
    super.key,
  });

  final Message message;
  final MessageActions actions;

  /// Shown above the first of a row of messages in a group.
  final String sender;

  /// The search found this one.
  final bool isHit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final mine = message.mine;
    final code = mine ? null : codeIn(message.text);
    final failed = message.state == MessageState.failed;
    final onBubble = mine ? colors.onPrimaryContainer : colors.onSurface;
    final width = MediaQuery.sizeOf(context).width * 0.8;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      child: Align(
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: width.clamp(0, 480)),
          child: Column(
            crossAxisAlignment: mine
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: [
              if (sender.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.sm),
                  child: Text(sender, style: theme.textTheme.labelLarge),
                ),
              Material(
                color: mine
                    ? colors.primaryContainer
                    : colors.surfaceContainerHighest,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  side: isHit
                      ? BorderSide(color: colors.primary, width: 2)
                      : BorderSide.none,
                ),
                child: InkWell(
                  onLongPress: () => actions.openMenu(message),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    child: DefaultTextStyle.merge(
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: onBubble,
                      ),
                      child: _content(),
                    ),
                  ),
                ),
              ),
              if (code != null)
                ActionChip(
                  avatar: const Icon(Icons.copy),
                  label: Text('Copy $code'),
                  onPressed: () => actions.copy(code),
                ),
              Text(
                [
                  timeOf(context, message.date),
                  if (mine) outcomeOf(message, actions.sms.people.nameOf),
                ].join(' · '),
                textAlign: mine ? TextAlign.end : TextAlign.start,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: failed ? colors.error : null,
                ),
              ),
              if (failed)
                OutlinedButton(
                  // The accent colour is too pale for text on the page.
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.onSurface,
                  ),
                  onPressed: () => actions.retry(message),
                  child: const Text('Try again'),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _content() {
    final Message(:subject, :text, :attachments, :download) = message;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.xs,
      children: [
        if (download != null)
          MmsNote(
            message: message,
            now: actions.sms.store.now(),
            onDownload: () => actions.download(message),
          ),
        for (final attachment in attachments)
          AttachmentView(
            key: ValueKey(attachment.uri),
            attachment: attachment,
            read: actions.sms.services.android.readBytes,
            onOpen: (bytes) => actions.open(attachment, bytes),
            onSave: () => actions.save(attachment),
            onLongPress: () => actions.openMenu(message),
          ),
        if (subject.isNotEmpty)
          Text(subject, style: const TextStyle(fontWeight: FontWeight.bold)),
        if (text.isNotEmpty)
          MessageText(
            text,
            onLink: actions.openLink,
            onPhone: actions.openNumber,
          ),
        if (download == null &&
            attachments.isEmpty &&
            subject.isEmpty &&
            text.isEmpty)
          const Text('No text', style: TextStyle(fontStyle: FontStyle.italic)),
      ],
    );
  }
}
