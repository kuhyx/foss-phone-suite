import 'dart:async';

import 'package:flutter/services.dart';
import 'package:suite_phone/sms/relay/relay_android.dart';
import 'package:suite_phone/sms/sms_android.dart';

/// Google Messages as a test wants it.
class FakeRelay implements RelayAndroid {
  final log = <String>[];

  /// Methods that fail, with the code and the message for the user.
  final failing = <String, (String, String)>{};
  bool paired = false;
  final sentFiles = <List<MmsPart>>[];

  /// What signing in gives; null when the user closes Google's page.
  String? emoji = '🦊';

  /// Signing in takes until this is done.
  Future<void>? slow;
  Completer<void>? _tap;

  final stateController = StreamController<String>.broadcast(sync: true);

  void _note(String method, [String detail = '']) {
    log.add(detail.isEmpty ? method : '$method $detail');
    if (failing[method] case (final code, final message)?) {
      throw PlatformException(code: code, message: message);
    }
  }

  /// The user taps the emoji in Google Messages.
  void tapEmoji() {
    paired = true;
    stateController.add('paired');
    _tap?.complete();
  }

  /// The try ends without a link.
  void refuse(String message) =>
      _tap!.completeError(PlatformException(code: 'failed', message: message));

  @override
  Future<bool> isPaired() async => paired;

  @override
  Future<String?> signIn() async {
    _note('signIn');
    await slow;
    return emoji;
  }

  @override
  Future<void> confirm() {
    _note('confirm');
    return (_tap = Completer<void>()).future;
  }

  @override
  Future<void> stopPairing() async {
    _note('stopPairing');
    if (_tap case final tap? when !tap.isCompleted) refuse('It was stopped.');
  }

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
  Future<void> openGoogleMessages() async => _note('openGoogleMessages');

  @override
  Stream<String> get states => stateController.stream;
}
