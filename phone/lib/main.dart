import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/app.dart';
import 'package:suite_phone/app/channel_android.dart';
import 'package:suite_phone/app/services.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(PhoneApp(services: Services(ChannelAndroid())));
}

/// What the call screen's own window runs.
@pragma('vm:entry-point')
void callMain() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(CallApp(services: Services(ChannelAndroid())));
}
