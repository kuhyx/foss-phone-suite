import 'dart:async';

import 'package:flutter/services.dart';

import 'package:suite_phone/app/android.dart';
import 'package:suite_phone/calls/call_state.dart';

/// Records what was asked and answers from the fields set by a test.
class FakeAndroid implements Android {
  /// Rows by URI; a selection is ignored unless [filter] is set.
  final tables = <String, List<DbRow>>{};
  List<DbRow>? Function(String uri, String? selection, List<String> args)?
  filter;

  final log = <String>[];
  final batches = <(String, List<Op>)>[];
  final granted = <String>{};
  bool grantsRequests = true;
  bool isDialer = false;
  bool acceptsRole = true;
  final flags = <String>{};
  final lists = <String, List<String>>{};
  List<Sim> simList = const [Sim('a', 'First')];
  final emergencyNumbers = <String>{'112'};
  final failing = <String>{};

  /// Lets a method answer only once its future is done.
  final waitFor = <String, Future<void>>{};
  final files = <String, Uint8List>{};

  /// Web pages by address; the phone is offline for all others.
  final pages = <String, String>{};
  final warnings = <String, String?>{};
  Uint8List? document;
  Uint8List? image;
  bool savesDocument = true;
  Uint8List? saved;
  List<String> readOnly = const [];
  CallsState state = const CallsState();
  Launch launch = const Launch();

  final launchController = StreamController<Launch>.broadcast(sync: true);
  final callController = StreamController<CallsState>.broadcast(sync: true);
  final changeController = StreamController<void>.broadcast(sync: true);

  List<Op> get ops => [for (final batch in batches) ...batch.$2];

  void _note(String method, [String detail = '']) {
    log.add(detail.isEmpty ? method : '$method $detail');
    if (failing.contains(method)) {
      throw PlatformException(code: 'failed', message: '$method failed');
    }
  }

  @override
  Future<List<DbRow>> query(
    String uri, {
    List<String>? projection,
    String? selection,
    List<String> args = const [],
    String? sort,
  }) async {
    _note('query', uri);
    await waitFor['query'];
    return filter?.call(uri, selection, args) ?? tables[uri] ?? [];
  }

  @override
  Future<List<String?>> batch(String authority, List<Op> ops) async {
    _note('batch', authority);
    batches.add((authority, ops));
    return [for (var i = 0; i < ops.length; i++) 'content://x/${100 + i}'];
  }

  @override
  Future<Uint8List?> readBytes(String uri) async {
    _note('readBytes', uri);
    return files[uri];
  }

  @override
  Future<String> fetch(String url) async {
    _note('fetch', url);
    return pages[url] ?? (throw PlatformException(code: 'failed'));
  }

  @override
  Future<void> warnOfCaller(String number, String? warning) async =>
      warnings[number] = warning;

  @override
  Future<bool> hasPermissions(List<String> names) async {
    _note('hasPermissions');
    return granted.containsAll(names);
  }

  @override
  Future<bool> requestPermissions(List<String> names) async {
    _note('requestPermissions', names.join(','));
    if (grantsRequests) granted.addAll(names);
    return granted.containsAll(names);
  }

  @override
  Future<void> openAppSettings() async => _note('openAppSettings');

  @override
  Future<bool> isDefaultDialer() async {
    _note('isDefaultDialer');
    return isDialer;
  }

  @override
  Future<bool> requestDefaultDialer() async {
    _note('requestDefaultDialer');
    return isDialer = acceptsRole;
  }

  @override
  Future<bool> getFlag(String key) async => flags.contains(key);

  @override
  Future<void> setFlag(String key) async => flags.add(key);

  @override
  Future<List<String>> getList(String key) async => lists[key] ?? const [];

  @override
  Future<void> setList(String key, List<String> values) async {
    _note('setList', key);
    lists[key] = values;
  }

  @override
  Future<List<Sim>> sims() async {
    _note('sims');
    return simList;
  }

  @override
  Future<bool> isEmergency(String number) async {
    _note('isEmergency', number);
    return emergencyNumbers.contains(number);
  }

  @override
  Future<void> placeCall(String number, {String? simId}) async {
    _note('placeCall', simId == null ? number : '$number on $simId');
    await waitFor['placeCall'];
  }

  @override
  Future<void> callVoicemail() async => _note('callVoicemail');

  @override
  Future<void> systemDial(String number) async => _note('systemDial', number);

  @override
  Future<void> sendSpecialCode(String code) async =>
      _note('sendSpecialCode', code);

  @override
  Future<void> openDeviceInfo() async => _note('openDeviceInfo');

  @override
  Future<void> openUri(String uri) async => _note('openUri', uri);

  @override
  Future<void> openDialPad() async => _note('openDialPad');

  @override
  Future<void> share(String uri, String mimeType) async => _note('share', uri);

  @override
  Future<Uint8List?> openDocument(List<String> mimeTypes) async {
    _note('openDocument');
    return document;
  }

  @override
  Future<bool> saveDocument(
    String name,
    String mimeType,
    Uint8List bytes,
  ) async {
    _note('saveDocument', name);
    saved = bytes;
    return savesDocument;
  }

  @override
  Future<Uint8List?> pickImage() async {
    _note('pickImage');
    return image;
  }

  @override
  Future<List<String>> readOnlyAccountTypes() async => readOnly;

  @override
  Future<void> clearMissedCalls() async => _note('clearMissedCalls');

  @override
  Future<CallsState> calls() async {
    _note('calls');
    return state;
  }

  @override
  Future<void> callAction(
    String action, [
    Map<String, Object?> args = const {},
  ]) async =>
      _note('callAction', [action, ...args.values.map((v) => '$v')].join(' '));

  @override
  Future<void> closeCallScreen() async => _note('closeCallScreen');

  @override
  Future<void> setProximity({required bool on}) async =>
      _note('setProximity', '$on');

  @override
  Future<Launch> initialLaunch() async => launch;

  @override
  Stream<Launch> get launches => launchController.stream;

  @override
  Stream<CallsState> get callChanges => callController.stream;

  @override
  Stream<void> get changes => changeController.stream;
}
