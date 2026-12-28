import 'dart:async';

import 'package:flutter/services.dart';
import 'package:suite_phone/sms/relay/relay_android.dart';
import 'package:suite_phone/sms/sms_android.dart';

/// Google Messages as a test wants it. Codes are `code 1`, `code 2`...
class FakeRelay implements RelayAndroid {
  final log = <String>[];

  /// Methods that fail, with the code and the message for the user.
  final failing = <String, (String, String)>{};
  bool paired = false;
  final sentFiles = <List<MmsPart>>[];

  /// Asking for a code takes until this is done.
  Future<void>? slow;
  int _codes = 0;

  final stateController = StreamController<String>.broadcast(sync: true);

  void _note(String method, [String detail = '']) {
    log.add(detail.isEmpty ? method : '$method $detail');
    if (failing[method] case (final code, final message)?) {
      throw PlatformException(code: code, message: message);
    }
  }

  /// Google Messages scans the code.
  void scan() {
    paired = true;
    stateController.add('paired');
  }

  @override
  Future<bool> isPaired() async => paired;

  @override
  Future<String> pair() async {
    _note('pair');
    await slow;
    return 'code ${++_codes}';
  }

  @override
  Future<void> stopPairing() async => _note('stopPairing');

  @override
  Future<void> unpair() async {
    // The link ends here also when Google Messages does not hear of it.
    paired = false;
    _note('unpair');
  }

  @override
  Future<void> send({
    required List<String> numbers,
    required String text,
    List<MmsPart> files = const [],
  }) async {
    final names = files.map((file) => '${file.type} ${file.name}').join(',');
    _note('send', '${numbers.join(',')} "$text" [$names]');
    sentFiles.add(files);
  }

  @override
  Future<void> markRead(List<String> numbers) async =>
      _note('markRead', numbers.join(','));

  @override
  Future<void> deleteThread(List<String> numbers) async =>
      _note('deleteThread', numbers.join(','));

  @override
  Future<void> deleteMessage(
    List<String> numbers, {
    required DateTime date,
    required String text,
  }) async => _note('deleteMessage', '${numbers.join(',')} "$text"');

  @override
  Future<void> sendPlain(List<String> numbers, String text) async =>
      _note('sendPlain', '${numbers.join(',')} "$text"');

  @override
  Future<void> openDefaultApps() async => _note('openDefaultApps');

  @override
  Stream<String> get states => stateController.stream;
}
