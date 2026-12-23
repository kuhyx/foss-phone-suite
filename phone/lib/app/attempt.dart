import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Runs [action], telling the user when Android refuses it.
Future<bool> attempt(
  BuildContext context,
  String what,
  Future<void> Function() action,
) async {
  try {
    await action();
    return true;
  } on PlatformException catch (e) {
    if (context.mounted) {
      showError(context, 'Could not $what. ${e.message ?? 'Try again.'}');
    }
    return false;
  }
}
