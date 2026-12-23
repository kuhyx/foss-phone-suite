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
      showToast(
        context,
        'Set Phone as your default phone app to block numbers.',
      );
    }
    return;
  }
  if (!context.mounted) return;
  final sure = await confirmDestructive(
    context,
    title: 'Block $number?',
    message: 'Its calls and messages will not reach you.',
    confirmLabel: 'Block',
  );
  if (!sure || !context.mounted) return;
  if (await attempt(
        context,
        'block the number',
        () => services.blocked.block(number),
      ) &&
      context.mounted) {
    showToast(context, '$number is blocked.');
  }
}
