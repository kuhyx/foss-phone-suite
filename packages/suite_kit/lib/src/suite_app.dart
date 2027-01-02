import 'package:clear_focus/clear_focus.dart';
import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

/// The MaterialApp of every suite app: shared theme, light or dark as the phone says.
class SuiteApp extends StatelessWidget {
  const new({required this.title, required this.home, this.navigatorKey, super.key});

  final String title;
  final Widget home;
  final GlobalKey<NavigatorState>? navigatorKey;

  @override
  Widget build(BuildContext context) => MaterialApp(
    builder: ClearFocus.builder,
    title: title,
    navigatorKey: navigatorKey,
    debugShowCheckedModeBanner: false,
    theme: buildLightTheme(),
    darkTheme: buildDarkTheme(),
    home: home,
  );
}
