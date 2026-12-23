import 'package:material_ui/material_ui.dart';
import 'package:suite_camera/app/camera_app.dart';
import 'package:suite_camera/core/channel_device.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(CameraApp(device: ChannelCameraDevice()));
}
