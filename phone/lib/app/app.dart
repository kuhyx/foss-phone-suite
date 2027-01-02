import 'package:clear_focus/clear_focus.dart';
import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/home_page.dart';
import 'package:suite_phone/app/services.dart';
import 'package:suite_phone/calls/call_screen.dart';

/// The main window.
class PhoneApp extends StatelessWidget {
  const new({required this.services, super.key});

  final Services services;

  @override
  Widget build(BuildContext context) => MaterialApp(
    builder: ClearFocus.builder,
    title: 'Phone',
    theme: buildLightTheme(),
    darkTheme: buildDarkTheme(),
    home: HomePage(services: services),
  );
}

/// The window shown during a call, also over the lock screen.
class CallApp extends StatelessWidget {
  const new({required this.services, super.key});

  final Services services;

  @override
  Widget build(BuildContext context) => MaterialApp(
    builder: ClearFocus.builder,
    title: 'Call',
    theme: buildLightTheme(),
    darkTheme: buildDarkTheme(),
    home: CallScreen(services: services),
  );
}
