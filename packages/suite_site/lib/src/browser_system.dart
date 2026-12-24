import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/services.dart';
import 'package:suite_kit/suite_kit.dart';
import 'package:suite_site/src/channels.dart';
import 'package:web/web.dart' as web;

/// The browser in the place of `SuiteKitPlugin.kt`. [share] hands the user the files with the given paths.
void answerSystemCalls({Future<void> Function(List<String> paths)? share}) {
  var microphone = false;

  Future<bool> has(List<Object?> permissions) async =>
      !permissions.contains(SuitePermission.microphone) || microphone || await _microphoneAllowed();

  answerCalls(SuiteSystem.channel, (method, arguments) async {
    switch (method) {
      case 'has':
        return await has(arguments['permissions']! as List<Object?>);
      case 'request':
        final permissions = arguments['permissions']! as List<Object?>;
        // Not every browser remembers the answer, so it is kept here as long as the page is open.
        if (permissions.contains(SuitePermission.microphone)) microphone = await _askForMicrophone();
        return await has(permissions);
      case 'openAppSettings':
        web.window.alert("Allow the microphone in your browser's address bar, then try again.");
      case 'openUri':
        web.window.open(arguments['uri']! as String, '_blank', 'noopener');
      case 'shareFiles' when share != null:
        await share((arguments['paths']! as List<Object?>).cast<String>());
      default:
        throw MissingPluginException(method);
    }
    return null;
  });
}

Future<bool> _microphoneAllowed() async {
  try {
    final query = {'name': 'microphone'}.jsify()! as JSObject;
    return (await web.window.navigator.permissions.query(query).toDart).state == 'granted';
  } on Object {
    // A browser that does not know this question.
    return false;
  }
}

Future<bool> _askForMicrophone() async {
  try {
    final wanted = web.MediaStreamConstraints(audio: true.toJS);
    final stream = await web.window.navigator.mediaDevices.getUserMedia(wanted).toDart;
    for (final track in stream.getTracks().toDart) {
      track.stop();
    }
    return true;
  } on Object {
    // Refused, or there is no microphone.
    return false;
  }
}
