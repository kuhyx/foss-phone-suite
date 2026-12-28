import 'dart:async';

import 'package:flutter/services.dart';
import 'package:suite_phone/sms/relay/relay_android.dart';
import 'package:suite_phone/sms/sms_android.dart';

/// [RelayAndroid] over the method channel that `RelayPlugin.kt` answers.
class ChannelRelay implements RelayAndroid {
  new() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'state') _states.add(call.arguments as String);
    });
  }

  static const _channel = MethodChannel(RelayAndroid.channelName);

  final _states = StreamController<String>.broadcast();

  @override
  Future<bool> isPaired() async =>
      (await _channel.invokeMethod<bool>('isPaired'))!;

  @override
  Future<String?> signIn() => _channel.invokeMethod('signIn');

  @override
  Future<void> confirm() => _channel.invokeMethod('confirm');

  @override
  Future<void> stopPairing() => _channel.invokeMethod('stopPairing');

  @override
  Future<void> unpair() => _channel.invokeMethod('unpair');

  @override
  Future<void> send({
    required List<String> numbers,
    required String text,
    List<MmsPart> files = const [],
  }) => _channel.invokeMethod('send', {
    'numbers': numbers,
    'text': text,
    'files': [
      for (final file in files)
        {'bytes': file.bytes, 'type': file.type, 'name': file.name},
    ],
  });

  @override
  Future<void> markRead(List<String> numbers) =>
      _channel.invokeMethod('markRead', {'numbers': numbers});

  @override
  Future<void> deleteThread(List<String> numbers) =>
      _channel.invokeMethod('deleteThread', {'numbers': numbers});

  @override
  Future<void> deleteMessage(
    List<String> numbers, {
    required DateTime date,
    required String text,
  }) => _channel.invokeMethod('deleteMessage', {
    'numbers': numbers,
    'date': date.millisecondsSinceEpoch,
    'text': text,
  });

  @override
  Future<void> sendPlain(List<String> numbers, String text) =>
      _channel.invokeMethod('sendPlain', {'numbers': numbers, 'text': text});

  @override
  Future<void> openDefaultApps() => _channel.invokeMethod('openDefaultApps');

  @override
  Future<void> openGoogleMessages() =>
      _channel.invokeMethod('openGoogleMessages');

  @override
  Stream<String> get states => _states.stream;
}
