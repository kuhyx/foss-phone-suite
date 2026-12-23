import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/android.dart';

/// What text messages add to the rest of the app.
class Messaging {
  const new({required this.write, this.tab, this.declineWithText});

  /// Behind every "message" button: contact page, call log, call history.
  final Future<void> Function(BuildContext context, Android android, String to)
  write;

  /// The "Messages" tab; the tab is hidden while this is null.
  final WidgetBuilder? tab;

  /// Offered on an incoming call once set.
  final Future<void> Function(String number)? declineWithText;
}

/// Until `lib/sms/` exists, messages are written in the phone's SMS app.
Future<void> writeInSystemSmsApp(
  BuildContext context,
  Android android,
  String to,
) => android.openUri('sms:${Uri.encodeComponent(to)}');

/// The one line that switches Messages on.
const messaging = Messaging(write: writeInSystemSmsApp);
