import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/access.dart';
import 'package:suite_phone/app/android.dart';
import 'package:suite_phone/app/attempt.dart';

const callPhone = 'android.permission.CALL_PHONE';
const readPhoneState = 'android.permission.READ_PHONE_STATE';
const _reason = 'To place calls, Phone needs your permission to call.';

/// Calls [number] exactly as typed.
///
/// An emergency number never waits for a dialog or a permission: when this
/// app cannot place it, the phone app that came with Android gets it at once.
Future<void> dial(BuildContext context, Android android, String number) async {
  if (number.trim().isEmpty) return;
  // The page may close before Android answers. The call goes on without it.
  Future<void> handOver() async {
    try {
      await android.systemDial(number);
    } on PlatformException catch (e) {
      if (!context.mounted) return;
      showError(
        context,
        'Could not place the call. ${e.message ?? 'Try again.'}',
      );
    }
  }

  if (await _isEmergency(android, number)) {
    if (!await _callForHelp(android, number) && context.mounted) {
      showError(
        context,
        'Phone could not call $number. '
        'Use the emergency call button on the lock screen.',
      );
    }
    return;
  }
  if (!context.mounted || await _secretCode(context, android, number)) return;
  if (!context.mounted) return;
  if (!await ensurePermissions(context, android, [
    callPhone,
    readPhoneState,
  ], _reason)) {
    // Calling may be allowed even though the SIM list is not.
    if (!await android.hasPermissions([callPhone])) {
      return await handOver();
    }
  }
  if (!context.mounted) return;
  final (cancelled, sim) = await _chooseSim(context, android);
  if (cancelled) return;
  try {
    await android.placeCall(number, simId: sim);
  } on PlatformException {
    await handOver();
  }
}

Future<bool> _isEmergency(Android android, String number) async {
  try {
    return await android.isEmergency(number);
  } on PlatformException {
    // Without a phone service Android cannot tell: know the common ones.
    return const {'112', '911', '999'}.contains(number.trim());
  }
}

/// Tries every way there is; returns whether one of them worked.
Future<bool> _callForHelp(Android android, String number) async {
  Future<bool> works(Future<void> Function() action) async {
    try {
      await action();
      return true;
    } on PlatformException {
      return false;
    }
  }

  var mayCall = false;
  await works(() async {
    mayCall =
        await android.isDefaultDialer() &&
        await android.hasPermissions([callPhone]);
  });
  return mayCall && await works(() => android.placeCall(number)) ||
      await works(() => android.systemDial(number)) ||
      await works(() => android.placeCall(number));
}

Future<(bool, String?)> _chooseSim(
  BuildContext context,
  Android android,
) async {
  final List<Sim> sims;
  try {
    sims = await android.sims();
  } on PlatformException {
    return (false, null); // Android then asks or picks itself.
  }
  if (sims.length < 2 || sims.any((sim) => sim.isDefault)) {
    return (false, null);
  }
  if (!context.mounted) return (true, null);
  final chosen = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          const ListTile(title: Text('Call with')),
          for (final sim in sims)
            ListTile(
              leading: const Icon(Icons.sim_card),
              title: Text(sim.label),
              onTap: () => Navigator.pop(context, sim.id),
            ),
        ],
      ),
    ),
  );
  return (chosen == null, chosen);
}

/// `*#06#` and `*#*#…#*#*` are not calls. Returns whether [number] was one.
Future<bool> _secretCode(
  BuildContext context,
  Android android,
  String number,
) async {
  if (number == '*#06#') {
    final open = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('IMEI'),
        content: const Text(
          'Android shows the IMEI only to its own apps. '
          'You find it under About phone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('About phone'),
          ),
        ],
      ),
    );
    if (open == true && context.mounted) {
      await attempt(context, 'open About phone', android.openDeviceInfo);
    }
    return true;
  }
  final secret = RegExp(r'^\*#\*#(\d+)#\*#\*$').firstMatch(number);
  if (secret == null) return false;
  await attempt(
    context,
    'run the code. Phone must be your default phone app',
    () => android.sendSpecialCode(secret[1]!),
  );
  return true;
}

/// The voicemail box, behind a long press on 1.
Future<void> dialVoicemail(BuildContext context, Android android) async {
  if (!await ensurePermissions(context, android, [callPhone], _reason)) return;
  if (!context.mounted) return;
  await attempt(context, 'call voicemail', android.callVoicemail);
}
