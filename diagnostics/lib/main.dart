import 'package:kuhy_diagnostics/src/home_page.dart';
import 'package:kuhy_diagnostics/src/plan.dart';
import 'package:kuhy_diagnostics/src/results.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suite_kit/suite_kit.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  runApp(
    SuiteApp(
      title: 'Diagnostics',
      home: HomePage(results: Results(prefs), plan: Plan(prefs)),
    ),
  );
}
