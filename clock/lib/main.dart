import 'package:kuhy_clock/src/home_page.dart';
import 'package:kuhy_clock/src/ring_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suite_kit/suite_kit.dart';
import 'package:timezone/data/latest_10y.dart';

/// [args] is empty, a page name (`alarms`, `timers`), or `ring` for the screen over the lock screen.
Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  if (args.contains('ring')) {
    // Nothing but the ringing: before the first unlock the preferences cannot be read.
    runApp(const SuiteApp(title: 'Clock', home: RingScreen()));
    return;
  }
  initializeTimeZones();
  final prefs = await SharedPreferences.getInstance();
  runApp(
    SuiteApp(
      title: 'Clock',
      home: HomePage(prefs: prefs, first: args.firstOrNull),
    ),
  );
}
