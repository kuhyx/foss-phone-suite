import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/sms/message.dart';
import 'package:suite_phone/sms/message_words.dart';

/// Stands for an MMS that was announced but is not on the phone yet: only for
/// a message with a `download` state.
class MmsNote extends StatelessWidget {
  const new({
    required this.message,
    required this.now,
    required this.onDownload,
    super.key,
  });

  final Message message;
  final DateTime now;

  /// Also called to try again.
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final expires = message.expires;
    final isExpired = expires != null && now.isAfter(expires);
    final (icon, title, hint, action) = switch (message.download!) {
      DownloadState.gone => (
        Icons.cloud_off,
        'This message is no longer available',
        'Ask for it to be sent again.',
        null,
      ),
      _ when isExpired => (
        Icons.cloud_off,
        'This message has expired',
        'Ask for it to be sent again.',
        null,
      ),
      DownloadState.waiting => (
        Icons.mms_outlined,
        'Message not downloaded',
        '',
        'Download',
      ),
      DownloadState.running => (
        Icons.downloading,
        'Downloading…',
        '',
        'Try again',
      ),
      DownloadState.failed => (
        Icons.error_outline,
        'Could not download this message',
        'Turn on mobile data, then try again.',
        'Try again',
      ),
    };
    final details = [
      if (message.size > 0) sizeName(message.size),
      if (action != null && expires != null)
        'Available until ${dayAndTime(context, expires, now)}',
    ].join('\n');
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon),
        const SizedBox(width: AppSpacing.sm),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.bodyLarge),
              for (final line in [hint, details])
                if (line.isNotEmpty)
                  Text(line, style: theme.textTheme.bodyMedium),
              if (action != null)
                Tooltip(
                  message: 'Get this message from the network',
                  child: OutlinedButton(
                    // The accent colour is too pale for text on a bubble.
                    style: OutlinedButton.styleFrom(
                      foregroundColor: theme.colorScheme.onSurface,
                    ),
                    onPressed: onDownload,
                    child: Text(action),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
