import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_camera/app/camera_page.dart';
import 'package:suite_camera/core/device.dart';

class CameraApp extends StatelessWidget {
  const new({required this.device, super.key});

  final CameraDevice device;

  @override
  Widget build(BuildContext context) => MaterialApp(
    builder: ClearFocus.builder,
    title: 'Camera',
    debugShowCheckedModeBanner: false,
    theme: buildLightTheme(),
    darkTheme: buildDarkTheme(),
    home: CameraPage(device: device),
  );
}
