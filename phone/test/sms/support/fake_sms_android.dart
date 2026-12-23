import 'dart:async';

import 'package:flutter/services.dart';
import 'package:suite_phone/sms/sms_android.dart';

/// Records what was asked and answers from the fields set by a test.
class FakeSmsAndroid implements SmsAndroid {
  final log = <String>[];

  /// Methods that fail, with the message the user should see.
  final failing = <String, String>{};
  bool isRole = true;
  bool acceptsRole = true;
  List<SmsSim> simList = const [SmsSim(1, 'Orange', isDefault: true)];

  /// Conversations by their sorted numbers.
  final threads = <String, int>{};
  final sentParts = <List<MmsPart>>[];

  /// Sending a text takes until this is done.
  Future<void>? slow;
  int mmsLimit = 300 * 1024;
  List<String> picked = const [];
  final infos = <String, FileInfo>{};

  /// Size of the JPEG for a side and quality; null for no picture.
  int? Function(int maxSide, int quality) jpegSize = (_, _) => 1000;

  /// A picture that can really be shown, instead of [jpegSize] empty bytes.
  Uint8List? picture;
  final stored = <String, String>{};
  SmsLaunch? launch;

  final launchController = StreamController<SmsLaunch>.broadcast(sync: true);
  final changeController = StreamController<void>.broadcast(sync: true);

  void _note(String method, [String detail = '']) {
    log.add(detail.isEmpty ? method : '$method $detail');
    if (failing[method] case final message?) {
      throw PlatformException(code: 'failed', message: message);
    }
  }

  @override
  Future<bool> isDefault() async => isRole;

  @override
  Future<bool> requestDefault() async {
    _note('requestDefault');
    return isRole = acceptsRole;
  }

  @override
  Future<List<SmsSim>> sims() async => simList;

  @override
  Future<int> threadFor(List<String> numbers) async {
    final key = ([...numbers]..sort()).join(',');
    _note('threadFor', key);
    return threads[key] ??= 100 + threads.length;
  }

  @override
  Future<List<String>> sendText({
    required int threadId,
    required List<String> numbers,
    required String text,
    required bool deliveryReport,
    int? simId,
  }) async {
    final report = deliveryReport ? ' with report' : '';
    _note('sendText', '$threadId ${numbers.join(',')} "$text" $simId$report');
    await slow;
    return [for (final _ in numbers) 'content://sms/9'];
  }

  @override
  Future<String> sendMms({
    required int threadId,
    required List<String> numbers,
    required String text,
    required List<MmsPart> parts,
    int? simId,
  }) async {
    final files = parts.map((part) => '${part.type} ${part.name}').join(',');
    _note('sendMms', '$threadId ${numbers.join(',')} "$text" [$files] $simId');
    sentParts.add(parts);
    return 'content://mms/9';
  }

  @override
  Future<void> retry(String uri) async => _note('retry', uri);

  @override
  Future<void> download(String uri) async => _note('download', uri);

  @override
  Future<int> maxMmsSize({int? simId}) async => mmsLimit;

  @override
  Future<List<String>> pickPictures() async {
    _note('pickPictures');
    return picked;
  }

  @override
  Future<List<String>> pickFiles() async {
    _note('pickFiles');
    return picked;
  }

  @override
  Future<FileInfo> fileInfo(String uri) async {
    _note('fileInfo', uri);
    return infos[uri] ??
        const FileInfo(type: 'image/jpeg', name: 'photo.jpg', size: 5000000);
  }

  @override
  Future<Uint8List?> jpeg(
    String uri, {
    required int maxSide,
    required int quality,
  }) async {
    _note('jpeg', '$uri $maxSide $quality');
    final size = jpegSize(maxSide, quality);
    return size == null ? null : picture ?? Uint8List(size);
  }

  @override
  Future<void> share({
    String? text,
    String? uri,
    String? type,
    String? name,
  }) async => _note('share', text ?? '$uri $type $name');

  @override
  Future<void> openFile(
    String uri, {
    required String type,
    required String name,
  }) async => _note('openFile', '$uri $type $name');

  @override
  Future<void> setOpenThread(int? threadId) async =>
      _note('setOpenThread', '$threadId');

  @override
  Future<void> clearNotification(int threadId) async =>
      _note('clearNotification', '$threadId');

  @override
  Future<Map<String, String>> prefs() async => {...stored};

  @override
  Future<void> setPref(String key, String? value) async {
    if (value == null) {
      stored.remove(key);
    } else {
      stored[key] = value;
    }
  }

  @override
  Future<SmsLaunch?> initialLaunch() async => launch;

  @override
  Stream<SmsLaunch> get launches => launchController.stream;

  @override
  Stream<void> get changes => changeController.stream;
}
