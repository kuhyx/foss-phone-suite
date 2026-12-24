import 'package:flutter/widgets.dart';
import 'package:kuhy_calculator/main.dart' as app;
import 'package:suite_site/suite_site.dart';

/// The calculator for https://kuhy.duckdns.org/apps.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  answerSystemCalls();
  await app.main();
}
