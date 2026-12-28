import 'package:flutter/services.dart';
import 'package:suite_phone/sms/message.dart';
import 'package:suite_phone/sms/sms.dart';
import 'package:suite_phone/sms/sms_access.dart';
import 'package:suite_phone/sms/sms_android.dart';

/// A file that waits to be sent.
typedef OutgoingFile = ({String uri, FileInfo info});

/// The files of a stored message, to send them once more.
List<OutgoingFile> filesOf(Message message) => [
  for (final Attachment(:uri, :type, :name) in message.attachments)
    (uri: uri, info: FileInfo(type: type, name: name, size: -1)),
];

/// Room for the text's packaging, addresses and layout in an MMS.
const int _overhead = 5 * 1024;

/// What a file sent through Google Messages may take. It makes the files
/// smaller itself where they go as an MMS.
const int _linkedRoom = 10 * 1024 * 1024;

/// Sends messages as SMS or MMS, whichever they need, or leaves that to Google
/// Messages while the app is linked to it.
class Outgoing {
  const new(this._sms);

  final Sms _sms;

  SmsAndroid get _android => _sms.android;

  bool isMms(List<String> numbers, List<OutgoingFile> files) =>
      files.isNotEmpty || (numbers.length > 1 && !_sms.prefs.groupAsSms);

  /// Throws a [PlatformException] with a message for the user when nothing
  /// was stored; the text must then stay in the text field.
  Future<void> send({
    required int threadId,
    required List<String> numbers,
    required String text,
    List<OutgoingFile> files = const [],
    int? simId,
  }) async {
    if (_sms.access.linked) {
      await _sms.relay.send(
        numbers: numbers,
        text: text,
        files: [
          for (final file in files)
            await _part(file, _linkedRoom, 'to be sent here', 2560),
        ],
      );
      return;
    }
    if (!isMms(numbers, files)) {
      await _android.sendText(
        threadId: threadId,
        numbers: numbers,
        text: text,
        deliveryReport: _sms.prefs.deliveryReports,
        simId: simId,
      );
      return;
    }
    final limit = await _android.maxMmsSize(simId: simId);
    // Four bytes is the most a letter takes.
    final room = limit - _overhead - text.length * 4;
    final parts = [
      for (final file in files)
        await _part(file, room ~/ files.length, 'for an MMS', 1600),
    ];
    await _android.sendMms(
      threadId: threadId,
      numbers: numbers,
      text: text,
      parts: parts,
      simId: simId,
    );
  }

  /// Sends SMS without Google Messages although the app is linked to it.
  Future<void> sendPlain(List<String> numbers, String text) async {
    final android = _sms.services.android;
    // It goes away with the role unless the user gave it as well.
    if (!await android.hasPermissions([sendSms]) &&
        !await android.requestPermissions([sendSms])) {
      throw _problem('Android does not let Phone send SMS.');
    }
    await _sms.relay.sendPlain(numbers, text);
  }

  /// [file] in at most [room] bytes; a picture is at most [side] pixels wide
  /// and high. [purpose] ends the sentence about a file that is too large.
  Future<MmsPart> _part(
    OutgoingFile file,
    int room,
    String purpose,
    int side,
  ) async {
    final (:uri, :info) = file;
    final isPicture = info.type.startsWith('image/');
    // A small GIF keeps moving when it is left alone.
    if (!isPicture || info.type == 'image/gif') {
      final bytes = await _sms.services.android.readBytes(uri);
      if (bytes != null && bytes.length <= room) {
        return MmsPart(bytes: bytes, type: info.type, name: info.name);
      }
      if (!isPicture) {
        throw _problem('${info.name} is too large $purpose.');
      }
    }
    for (final maxSide in [side, 1024, 640, 320]) {
      for (final quality in const [85, 65, 45]) {
        final bytes = await _android.jpeg(
          uri,
          maxSide: maxSide,
          quality: quality,
        );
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
      PlatformException(code: 'not_sent', message: message);
}
