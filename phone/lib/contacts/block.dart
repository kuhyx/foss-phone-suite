import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/attempt.dart';
import 'package:suite_phone/app/services.dart';

/// Adds [number] to Android's block list after asking.
Future<void> blockNumber(
  BuildContext context,
  Services services,
  String number,
) async {
  if (!await services.android.isDefaultDialer()) {
    if (context.mounted) {
      showToast(context, '⚠ Default');
    }
    return;
  }
  if (!context.mounted) return;
  final sure = await confirmDestructive(
    context,
    title: 'Block $number?',
    message: '✕ 📞 ✕ 💬',
    confirmLabel: 'Block',
  );
  if (!sure || !context.mounted) return;
  if (await attempt(context, 'Block', () => services.blocked.block(number)) &&
      context.mounted) {
    showToast(context, 'Blocked: $number');
  }
}
