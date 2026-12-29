import 'package:flutter/services.dart';
import 'package:suite_phone/app/services.dart';
import 'package:suite_phone/calls/spam.dart';

/// Tells Android what speaks against [number], which rings right now. Without
/// an answer it would wait, so a failure is one too.
Future<void> checkCaller(Services services, String number) async {
  SpamReason? reason;
  try {
    reason = await _reasonAgainst(services, number);
  } on PlatformException {
    // The phone rings as it would without this.
  }
  await services.android.warnOfCaller(
    number,
    reason == null ? null : '${reason.label} · ${reason.words}',
  );
}

Future<SpamReason?> _reasonAgainst(Services services, String number) async {
  await services.directory.reload();
  final calls = await services.log.all();
  Future<SpamList> list() =>
      services.spam.list(calls, isContact: services.directory.has);
  final known = await list();
  final reason = known.reasonFor(number);
  if (reason != null) return reason;
  await services.spam.rate(known, [number], DateTime.now());
  return (await list()).reasonFor(number);
}
