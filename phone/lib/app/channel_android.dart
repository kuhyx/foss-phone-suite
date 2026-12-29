import 'dart:async';

import 'package:flutter/services.dart';
import 'package:suite_phone/app/android.dart';
import 'package:suite_phone/calls/call_state.dart';

/// [Android] over the method channel that `Bridge.kt` answers.
class ChannelAndroid implements Android {
  new() {
    _channel.setMethodCallHandler(_onCall);
  }

  static const _channel = MethodChannel('suite_phone/android');

  final _launches = StreamController<Launch>.broadcast();
  final _calls = StreamController<CallsState>.broadcast();
  final _changes = StreamController<void>.broadcast();

  Future<void> _onCall(MethodCall call) async {
    final args = call.arguments;
    switch (call.method) {
      case 'launched':
        _launches.add(_launch(args as Map<Object?, Object?>));
      case 'calls':
        _calls.add(CallsState.fromMap(args as Map<Object?, Object?>));
      case 'changed':
        _changes.add(null);
    }
  }

  static Launch _launch(Map<Object?, Object?> map) => Launch(
    action: map['action'] as String? ?? '',
    data: map['data'] as String? ?? '',
    type: map['type'] as String? ?? '',
  );

  Future<T> _invoke<T>(String method, [Object? args]) async =>
      (await _channel.invokeMethod<T>(method, args)) as T;

  @override
  Future<List<DbRow>> query(
    String uri, {
    List<String>? projection,
    String? selection,
    List<String> args = const [],
    String? sort,
  }) async {
    final rows = await _invoke<List<Object?>>('query', {
      'uri': uri,
      'projection': projection,
      'selection': selection,
      'args': args,
      'sort': sort,
    });
    return [for (final row in rows) (row! as Map<Object?, Object?>).cast()];
  }

  @override
  Future<List<String?>> batch(String authority, List<Op> ops) async {
    final results = await _invoke<List<Object?>>('batch', {
      'authority': authority,
      'ops': [for (final op in ops) op.toMap()],
    });
    return results.cast();
  }

  @override
  Future<Uint8List?> readBytes(String uri) => _invoke('readBytes', uri);

  @override
  Future<String> fetch(String url) => _invoke('fetch', url);

  @override
  Future<bool> hasPermissions(List<String> names) =>
      _invoke('hasPermissions', names);

  @override
  Future<bool> requestPermissions(List<String> names) =>
      _invoke('requestPermissions', names);

  @override
  Future<void> openAppSettings() => _invoke('openAppSettings');

  @override
  Future<bool> isDefaultDialer() => _invoke('isDefaultDialer');

  @override
  Future<bool> requestDefaultDialer() => _invoke('requestDefaultDialer');

  @override
  Future<bool> getFlag(String key) => _invoke('getFlag', key);

  @override
  Future<void> setFlag(String key) => _invoke('setFlag', key);

  @override
  Future<List<String>> getList(String key) async =>
      (await _invoke<List<Object?>>('getList', key)).cast();

  @override
  Future<void> setList(String key, List<String> values) =>
      _invoke('setList', {'key': key, 'values': values});

  @override
  Future<List<Sim>> sims() async {
    final list = await _invoke<List<Object?>>('sims');
    return [
      for (final item in list.cast<Map<Object?, Object?>>())
        Sim(
          item['id']! as String,
          item['label']! as String,
          isDefault: item['isDefault'] == true,
        ),
    ];
  }

  @override
  Future<bool> isEmergency(String number) => _invoke('isEmergency', number);

  @override
  Future<void> placeCall(String number, {String? simId}) =>
      _invoke('placeCall', {'number': number, 'simId': simId});

  @override
  Future<void> callVoicemail() => _invoke('callVoicemail');

  @override
  Future<void> systemDial(String number) => _invoke('systemDial', number);

  @override
  Future<void> sendSpecialCode(String code) => _invoke('sendSpecialCode', code);

  @override
  Future<void> openDeviceInfo() => _invoke('openDeviceInfo');

  @override
  Future<void> openUri(String uri) => _invoke('openUri', uri);

  @override
  Future<void> openDialPad() => _invoke('openDialPad');

  @override
  Future<void> share(String uri, String mimeType) =>
      _invoke('share', {'uri': uri, 'type': mimeType});

  @override
  Future<Uint8List?> openDocument(List<String> mimeTypes) =>
      _invoke('openDocument', mimeTypes);

  @override
  Future<bool> saveDocument(String name, String mimeType, Uint8List bytes) =>
      _invoke('saveDocument', {'name': name, 'type': mimeType, 'bytes': bytes});

  @override
  Future<Uint8List?> pickImage() => _invoke('pickImage');

  @override
  Future<List<String>> readOnlyAccountTypes() async =>
      (await _invoke<List<Object?>>('readOnlyAccountTypes')).cast();

  @override
  Future<void> clearMissedCalls() => _invoke('clearMissedCalls');

  @override
  Future<CallsState> calls() async =>
      CallsState.fromMap(await _invoke<Map<Object?, Object?>>('calls'));

  @override
  Future<void> callAction(
    String action, [
    Map<String, Object?> args = const {},
  ]) => _invoke('callAction', {'action': action, ...args});

  @override
  Future<void> closeCallScreen() => _invoke('closeCallScreen');

  @override
  Future<void> warnOfCaller(String number, String? warning) =>
      _invoke('warnOfCaller', {'number': number, 'warning': warning});

  @override
  Future<void> setProximity({required bool on}) => _invoke('setProximity', on);

  @override
  Future<Launch> initialLaunch() async =>
      _launch(await _invoke<Map<Object?, Object?>>('initialLaunch'));

  @override
  Stream<Launch> get launches => _launches.stream;

  @override
  Stream<CallsState> get callChanges => _calls.stream;

  @override
  Stream<void> get changes => _changes.stream;
}
