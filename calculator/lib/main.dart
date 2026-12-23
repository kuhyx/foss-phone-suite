import 'package:kuhy_calculator/src/calculator.dart';
import 'package:kuhy_calculator/src/calculator_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suite_kit/suite_kit.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final calculator = Calculator(await SharedPreferences.getInstance());
  runApp(
    SuiteApp(
      title: 'Calculator',
      home: CalculatorPage(calculator: calculator),
    ),
  );
}
