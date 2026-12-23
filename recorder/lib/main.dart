import 'package:kuhy_recorder/src/home_page.dart';
import 'package:kuhy_recorder/src/recorder_settings.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suite_kit/suite_kit.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = RecorderSettings(await SharedPreferences.getInstance());
  runApp(
    SuiteApp(
      title: 'Recorder',
      home: HomePage(settings: settings),
    ),
  );
}
