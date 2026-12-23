import 'package:flutter/services.dart';
import 'package:suite_phone/app/android.dart';
import 'package:suite_phone/sms/sms_android.dart';
import 'package:suite_phone/sms/sms_prefs.dart';

/// A file that waits to be sent.
typedef OutgoingFile = ({String uri, FileInfo info});

/// Room for the text's packaging, addresses and layout in an MMS.
const int _overhead = 5 * 1024;

/// Sends messages as SMS or MMS, whichever they need.
class Outgoing {
  const new(this._android, this._sms, this._prefs);

  final Android _android;
  final SmsAndroid _sms;
  final SmsPrefs _prefs;

  bool isMms(List<String> numbers, List<OutgoingFile> files) =>
      files.isNotEmpty || (numbers.length > 1 && !_prefs.groupAsSms);

  /// Throws a [PlatformException] with a message for the user when nothing
  /// was stored; the text must then stay in the text field.
  Future<void> send({
    required int threadId,
    required List<String> numbers,
    required String text,
    List<OutgoingFile> files = const [],
    int? simId,
  }) async {
    if (!isMms(numbers, files)) {
      await _sms.sendText(
        threadId: threadId,
        numbers: numbers,
        text: text,
        deliveryReport: _prefs.deliveryReports,
        simId: simId,
      );
      return;
    }
    final limit = await _sms.maxMmsSize(simId: simId);
    // Four bytes is the most a letter takes.
    final room = limit - _overhead - text.length * 4;
    final parts = [
      for (final file in files) await _part(file, room ~/ files.length),
    ];
    await _sms.sendMms(
      threadId: threadId,
      numbers: numbers,
      text: text,
      parts: parts,
      simId: simId,
    );
  }

  Future<MmsPart> _part(OutgoingFile file, int room) async {
    final (:uri, :info) = file;
    final isPicture = info.type.startsWith('image/');
    // A small GIF keeps moving when it is left alone.
    if (!isPicture || info.type == 'image/gif') {
      final bytes = await _android.readBytes(uri);
      if (bytes != null && bytes.length <= room) {
        return MmsPart(bytes: bytes, type: info.type, name: info.name);
      }
      if (!isPicture) {
        throw _problem('${info.name} is too large for an MMS.');
      }
    }
    for (final side in const [1600, 1024, 640, 320]) {
      for (final quality in const [85, 65, 45]) {
        final bytes = await _sms.jpeg(uri, maxSide: side, quality: quality);
        if (bytes == null) {
          throw _problem('${info.name} cannot be read. Choose another one.');
        }
        if (bytes.length <= room) {
          final name = info.name.replaceFirst(RegExp(r'\.\w+$'), '');
          return MmsPart(bytes: bytes, type: 'image/jpeg', name: '$name.jpg');
        }
      }
    }
    throw _problem('The pictures do not fit into one MMS. Send fewer.');
  }

  static PlatformException _problem(String message) =>
      PlatformException(code: 'too_large', message: message);
}
