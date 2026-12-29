import 'dart:typed_data';

import 'package:suite_phone/calls/call_state.dart';

/// A row of an Android content provider.
typedef DbRow = Map<String, Object?>;

/// One step of a provider transaction.
class Op {
  const new insert(this.uri, this.values, {this.backRefs = const {}})
    : type = 'insert',
      selection = null,
      args = const [];

  const new update(
    this.uri,
    this.values, {
    this.selection,
    this.args = const [],
  }) : type = 'update',
       backRefs = const {};

  const new delete(this.uri, {this.selection, this.args = const []})
    : type = 'delete',
      values = const {},
      backRefs = const {};

  final String type;
  final String uri;
  final DbRow values;
  final String? selection;
  final List<String> args;

  /// Columns filled with the id an earlier op of the same batch created.
  final Map<String, int> backRefs;

  Map<String, Object?> toMap() => {
    'type': type,
    'uri': uri,
    'values': values,
    'selection': selection,
    'args': args,
    'backRefs': backRefs,
  };
}

/// A SIM that can place calls.
class Sim {
  const new(this.id, this.label, {this.isDefault = false});

  final String id;
  final String label;
  final bool isDefault;
}

/// What another app, a link or a notification asked this app to open.
class Launch {
  const new({this.action = '', this.data = '', this.type = ''});

  final String action;
  final String data;
  final String type;
}

/// Everything the app asks of Android. Kotlin only passes these through.
abstract interface class Android {
  Future<List<DbRow>> query(
    String uri, {
    List<String>? projection,
    String? selection,
    List<String> args = const [],
    String? sort,
  });
  Future<List<String?>> batch(String authority, List<Op> ops);
  Future<Uint8List?> readBytes(String uri);

  /// The text of a web page, also of one that says there is no such page.
  Future<String> fetch(String url);

  Future<bool> hasPermissions(List<String> names);
  Future<bool> requestPermissions(List<String> names);
  Future<void> openAppSettings();
  Future<bool> isDefaultDialer();
  Future<bool> requestDefaultDialer();
  Future<bool> getFlag(String key);
  Future<void> setFlag(String key);
  Future<List<String>> getList(String key);
  Future<void> setList(String key, List<String> values);

  Future<List<Sim>> sims();
  Future<bool> isEmergency(String number);
  Future<void> placeCall(String number, {String? simId});
  Future<void> callVoicemail();

  /// Opens the phone app that came with Android with [number] filled in.
  Future<void> systemDial(String number);
  Future<void> sendSpecialCode(String code);
  Future<void> openDeviceInfo();
  Future<void> openUri(String uri);
  Future<void> openDialPad();
  Future<void> share(String uri, String mimeType);
  Future<Uint8List?> openDocument(List<String> mimeTypes);
  Future<bool> saveDocument(String name, String mimeType, Uint8List bytes);
  Future<Uint8List?> pickImage();
  Future<List<String>> readOnlyAccountTypes();
  Future<void> clearMissedCalls();

  Future<CallsState> calls();
  Future<void> callAction(
    String action, [
    Map<String, Object?> args = const {},
  ]);
  Future<void> closeCallScreen();

  /// The answer about the stranger who rings; null when nothing speaks
  /// against [number].
  Future<void> warnOfCaller(String number, String? warning);
  Future<void> setProximity({required bool on});

  Future<Launch> initialLaunch();
  Stream<Launch> get launches;
  Stream<CallsState> get callChanges;

  /// Contacts or the call log changed.
  Stream<void> get changes;
}
