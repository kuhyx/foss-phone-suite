import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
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
          const EmptyState(
            icon: Icons.message_outlined,
            title: 'Your messages',
            message:
                'Make Phone your default messages app to read, send and '
                'receive them here. Or only read them, and keep your '
                'other messages app.',
          ),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: AppSpacing.sm,
            children: [
              OutlinedButton(
                onPressed: sms.allowReading,
                child: const Text('Only read'),
              ),
              FilledButton(
                onPressed: sms.becomeDefault,
                child: const Text('Set as default'),
              ),
            ],
          ),
          if (sms.access.refused) _OpenSettings(sms),
          const SizedBox(height: AppSpacing.xxl),
        ],
      ),
    ),
  );
}

/// Says what does not work until this is the default messages app.
class RoleNote extends StatelessWidget {
  const new({required this.sms, this.onOther, super.key});

  final Sms sms;

  /// Opens the conversation in the app that may send.
  final VoidCallback? onOther;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    bottom: false,
    child: Card(
      margin: const EdgeInsets.all(AppSpacing.sm),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Phone can only show your messages. Make it your default '
              'messages app to send, receive and delete them here.',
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
                FilledButton(
                  onPressed: sms.becomeDefault,
                  child: const Text('Set as default'),
                ),
              ],
            ),
          ],
        ),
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
