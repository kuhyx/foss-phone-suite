import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_web_plugins/flutter_web_plugins.dart';

/// Answers every call the app makes on [channel].
void answerCalls(
  MethodChannel channel,
  FutureOr<Object?> Function(String method, Map<String, Object?> arguments) answer,
) {
  webPluginRegistrar.registerMessageHandler();
  MethodChannel(channel.name, const StandardMethodCodec(), webPluginRegistrar).setMethodCallHandler(
    (call) async => await answer(
      call.method,
      (call.arguments as Map<Object?, Object?>? ?? const {}).cast<String, Object?>(),
    ),
  );
}

/// Sends the app events on [channel], beginning with [first] whenever it starts to listen.
void Function(Object? event) sendEvents(EventChannel channel, Object? Function() first) {
  late final StreamController<Object?> events;
  events = StreamController.broadcast(onListen: () => events.add(first()));
  PluginEventChannel<Object?>(
    channel.name,
    const StandardMethodCodec(),
    webPluginRegistrar,
  ).setController(events);
  return events.add;
}
