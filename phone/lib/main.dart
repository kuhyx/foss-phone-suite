import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/app.dart';
import 'package:suite_phone/app/channel_android.dart';
import 'package:suite_phone/app/services.dart';
import 'package:suite_phone/sms/channel_sms_android.dart';
import 'package:suite_phone/sms/messaging.dart';
import 'package:suite_phone/sms/relay/channel_relay.dart';

Services _services() => Services(
  ChannelAndroid(),
  messaging: smsMessaging(ChannelSmsAndroid(), ChannelRelay()),
);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(PhoneApp(services: _services()));
}

/// What the call screen's own window runs.
@pragma('vm:entry-point')
void callMain() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(CallApp(services: _services()));
}
