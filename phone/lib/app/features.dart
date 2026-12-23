import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/services.dart';

/// What text messages add to the rest of the app.
class Messaging {
  const new({required this.write, this.tab, this.declineWithText});

  /// Behind every "message" button: contact page, call log, call history.
  final Future<void> Function(
    BuildContext context,
    Services services,
    String to,
  )
  write;

  /// The "Messages" tab; the tab is hidden while this is null.
  /// `show` brings the tab to the front, for a tapped notification or a link.
  final Widget Function(Services services, VoidCallback show)? tab;

  /// Offered on an incoming call once set. It lets the user pick an answer
  /// first; only then `decline` ends the call and the answer is sent.
  final Future<void> Function(
    BuildContext context,
    Services services,
    String number, {
    required VoidCallback decline,
  })?
  declineWithText;
}

/// Until `lib/sms/` exists, messages are written in the phone's SMS app.
Future<void> writeInSystemSmsApp(
  BuildContext context,
  Services services,
  String to,
) => services.android.openUri('sms:${Uri.encodeComponent(to)}');

/// The one line that switches Messages on.
const messaging = Messaging(write: writeInSystemSmsApp);
