import 'dart:async';

import 'package:flutter/services.dart';
import 'package:suite_phone/sms/sms_android.dart';

/// [SmsAndroid] over the method channel that `SmsPlugin.kt` answers.
class ChannelSmsAndroid implements SmsAndroid {
  new() {
    _channel.setMethodCallHandler(_onCall);
  }

  static const _channel = MethodChannel(SmsAndroid.channelName);

  final _launches = StreamController<SmsLaunch>.broadcast();
  final _changes = StreamController<void>.broadcast();

  Future<void> _onCall(MethodCall call) async {
    switch (call.method) {
      case 'launched':
        _launches.add(_launch(call.arguments as Map<Object?, Object?>));
      case 'changed':
        _changes.add(null);
    }
  }

  static SmsLaunch _launch(Map<Object?, Object?> map) => SmsLaunch(
    link: map['link'] as String? ?? '',
    text: map['text'] as String? ?? '',
    files: (map['files'] as List<Object?>? ?? const []).cast(),
    threadId: map['threadId'] as int?,
  );

  Future<T> _invoke<T>(String method, [Map<String, Object?>? args]) async =>
      (await _channel.invokeMethod<T>(method, args)) as T;

  @override
  Future<bool> isDefault() => _invoke('isDefault');

  @override
  Future<bool> requestDefault() => _invoke('requestDefault');

  @override
  Future<List<SmsSim>> sims() async => [
    for (final sim in await _invoke<List<Object?>>('sims'))
      if (sim case {
        'id': final int id,
        'label': final String label,
        'isDefault': final bool isDefault,
      })
        SmsSim(id, label, isDefault: isDefault),
  ];

  @override
  Future<int> threadFor(List<String> numbers) =>
      _invoke('threadFor', {'numbers': numbers});

  @override
  Future<List<String>> sendText({
    required int threadId,
    required List<String> numbers,
    required String text,
    required bool deliveryReport,
    int? simId,
  }) async => (await _invoke<List<Object?>>('sendText', {
    'threadId': threadId,
    'numbers': numbers,
    'text': text,
    'simId': simId,
    'deliveryReport': deliveryReport,
  })).cast();

  @override
  Future<String> sendMms({
    required int threadId,
    required List<String> numbers,
    required String text,
    required List<MmsPart> parts,
    int? simId,
  }) => _invoke('sendMms', {
    'threadId': threadId,
    'numbers': numbers,
    'text': text,
    'parts': [
      for (final part in parts)
        {'bytes': part.bytes, 'type': part.type, 'name': part.name},
    ],
    'simId': simId,
  });

  @override
  Future<void> retry(String uri) => _invoke('retry', {'uri': uri});

  @override
  Future<void> download(String uri) => _invoke('download', {'uri': uri});

  @override
  Future<int> maxMmsSize({int? simId}) =>
      _invoke('maxMmsSize', {'simId': simId});

  @override
  Future<List<String>> pickPictures() async =>
      (await _invoke<List<Object?>>('pickPictures')).cast();

  @override
  Future<List<String>> pickFiles() async =>
      (await _invoke<List<Object?>>('pickFiles')).cast();

  @override
  Future<FileInfo> fileInfo(String uri) async {
    final map = await _invoke<Map<Object?, Object?>>('fileInfo', {'uri': uri});
    return FileInfo(
      type: map['type']! as String,
      name: map['name']! as String,
      size: map['size']! as int,
    );
  }

  @override
  Future<Uint8List?> jpeg(
    String uri, {
    required int maxSide,
    required int quality,
  }) => _invoke('jpeg', {'uri': uri, 'maxSide': maxSide, 'quality': quality});

  @override
  Future<void> share({String? text, String? uri, String? type, String? name}) =>
      _invoke('share', {'text': text, 'uri': uri, 'type': type, 'name': name});

  @override
  Future<void> openFile(
    String uri, {
    required String type,
    required String name,
  }) => _invoke('openFile', {'uri': uri, 'type': type, 'name': name});

  @override
  Future<void> setOpenThread(int? threadId) =>
      _invoke('setOpenThread', {'threadId': threadId});

  @override
  Future<void> clearNotification(int threadId) =>
      _invoke('clearNotification', {'threadId': threadId});

  @override
  Future<Map<String, String>> prefs() async =>
      (await _invoke<Map<Object?, Object?>>('prefs')).cast();

  @override
  Future<void> setPref(String key, String? value) =>
      _invoke('setPref', {'key': key, 'value': value});

  @override
  Future<SmsLaunch?> initialLaunch() async {
    final map = await _invoke<Map<Object?, Object?>?>('initialLaunch');
    return map == null ? null : _launch(map);
  }

  @override
  Stream<SmsLaunch> get launches => _launches.stream;

  @override
  Stream<void> get changes => _changes.stream;
}
