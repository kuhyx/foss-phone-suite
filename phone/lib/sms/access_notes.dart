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
          const EmptyState(
            icon: Icons.message_outlined,
            title: 'Messages',
            message: '',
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
                OutlinedButton.icon(
                  onPressed: sms.allowReading,
                  icon: const Icon(Icons.visibility),
                  label: const Text('Read'),
                ),
                FilledButton.icon(
                  onPressed: sms.becomeDefault,
                  icon: const Icon(Icons.message),
                  label: const Text('Default'),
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
          const ListTile(
            leading: Icon(Icons.visibility),
            title: Text('Read-only'),
          ),
          OverflowBar(
            alignment: MainAxisAlignment.end,
            spacing: AppSpacing.sm,
            overflowAlignment: OverflowBarAlignment.end,
            children: [
              if (onOther != null)
                TextButton(onPressed: onOther, child: const Text('Elsewhere')),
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
                child: const Text('Default'),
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
    child: const Text('Settings'),
  );
}
