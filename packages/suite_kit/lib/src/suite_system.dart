import 'package:flutter/services.dart';

/// Android permission names the suite asks for.
abstract final class SuitePermission {
  static const allFiles = 'all_files';
  static const camera = 'android.permission.CAMERA';
  static const microphone = 'android.permission.RECORD_AUDIO';
  static const notifications = 'android.permission.POST_NOTIFICATIONS';
  static const readAudio = 'android.permission.READ_MEDIA_AUDIO';
}

/// Permissions, sharing and opening files, over the plugin's one channel.
class SuiteSystem {
  const new();

  static const channel = MethodChannel('suite_kit/system');

  Future<bool> has(List<String> permissions) async =>
      await channel.invokeMethod<bool>('has', {'permissions': permissions}) ?? false;

  Future<bool> request(List<String> permissions) async =>
      await channel.invokeMethod<bool>('request', {'permissions': permissions}) ?? false;

  Future<void> openAppSettings() => channel.invokeMethod<void>('openAppSettings');

  Future<void> openFile(String path, String mime) =>
      channel.invokeMethod<void>('openFile', {'path': path, 'mime': mime});

  Future<void> openUri(String uri, {String? mime}) =>
      channel.invokeMethod<void>('openUri', {'uri': uri, 'mime': mime});

  Future<void> shareFiles(List<String> paths, {String mime = '*/*'}) =>
      channel.invokeMethod<void>('shareFiles', {'paths': paths, 'mime': mime});

  /// Moves a photo or video from [path] into the phone's gallery; returns its content URI.
  Future<String> saveMedia(String path, String mime) async =>
      (await channel.invokeMethod<String>('saveMedia', {'path': path, 'mime': mime}))!;
}
