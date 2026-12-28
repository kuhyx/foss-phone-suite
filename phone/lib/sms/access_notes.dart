import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/sms/relay/link_page.dart';
import 'package:suite_phone/sms/sms.dart';

/// Shown instead of the conversations while they may not be read.
class AskAccess extends StatelessWidget {
  const new({required this.sms, super.key});

  final Sms sms;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          EmptyState(
            icon: Icons.message_outlined,
            title: 'Your messages',
            message: sms.access.paired
                ? 'Allow Phone to read them. Google Messages sends and '
                      'receives them.'
                : 'Make Phone your default messages app to read, send and '
                      'receive them here. Or only read them, and keep your '
                      'other messages app.',
          ),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: AppSpacing.sm,
            children: [
              if (sms.access.paired)
                FilledButton(
                  onPressed: sms.allowReading,
                  child: const Text('Allow'),
                )
              else ...[
                OutlinedButton(
                  onPressed: sms.allowReading,
                  child: const Text('Only read'),
                ),
                FilledButton(
                  onPressed: sms.becomeDefault,
                  child: const Text('Set as default'),
                ),
              ],
            ],
          ),
          if (sms.access.refused) _OpenSettings(sms),
          const SizedBox(height: AppSpacing.xxl),
        ],
      ),
    ),
  );
}

/// Says what does not work until this is the default messages app, or linked
/// to it.
class RoleNote extends StatelessWidget {
  const new({required this.sms, this.onOther, super.key});

  final Sms sms;

  /// Opens the conversation in the app that may send.
  final VoidCallback? onOther;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    bottom: false,
    child: AppCard(
      margin: const EdgeInsets.all(AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Phone can only show your messages. Make it your default '
            'messages app to send, receive and delete them here. Or link it '
            'to Google Messages, which also sends RCS chats.',
          ),
          OverflowBar(
            alignment: MainAxisAlignment.end,
            spacing: AppSpacing.sm,
            overflowAlignment: OverflowBarAlignment.end,
            children: [
              if (onOther != null)
                TextButton(
                  onPressed: onOther,
                  child: const Text('Open in other app'),
                ),
              if (sms.access.refused) _OpenSettings(sms),
              TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(builder: (_) => LinkPage(sms: sms)),
                ),
                child: const Text('Link'),
              ),
              FilledButton(
                onPressed: sms.becomeDefault,
                child: const Text('Set as default'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

/// The way out once Android no longer asks.
class _OpenSettings extends StatelessWidget {
  const new(this.sms);

  final Sms sms;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: sms.services.android.openAppSettings,
    child: const Text('Open settings'),
  );
}
