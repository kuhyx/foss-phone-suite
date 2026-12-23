import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/attempt.dart';
import 'package:suite_phone/calls/dialer.dart';
import 'package:suite_phone/contacts/edit_page.dart';
import 'package:suite_phone/sms/actions_sheet.dart';
import 'package:suite_phone/sms/conversation.dart';
import 'package:suite_phone/sms/message.dart';
import 'package:suite_phone/sms/message_details.dart';
import 'package:suite_phone/sms/new_message_page.dart';
import 'package:suite_phone/sms/open.dart';
import 'package:suite_phone/sms/picture_page.dart';
import 'package:suite_phone/sms/sms.dart';
import 'package:suite_phone/sms/sms_android.dart';

/// What the user can do with a message and the things in it. The context is
/// the one of the page, because a bubble may be gone when a question is
/// answered.
class MessageActions {
  new(this._context, this.sms, this._conversation);

  final BuildContext _context;
  final Sms sms;
  final Conversation _conversation;
  final _retrying = <String>{};

  Future<void> copy(String text) =>
      Clipboard.setData(ClipboardData(text: text));

  Future<void> openLink(String uri) => attempt(
    _context,
    'open the link',
    () => sms.services.android.openUri(uri),
  );

  /// Offers what one can do with a phone number.
  Future<void> openNumber(String number) =>
      showActions(_context, title: sms.people.nameOf(number), [
        (
          icon: Icons.call,
          label: 'Call',
          run: () => dial(_context, sms.services.android, number),
        ),
        (
          icon: Icons.message,
          label: 'Send message',
          run: () => writeTo(_context, sms, [number]),
        ),
        (icon: Icons.copy, label: 'Copy number', run: () => copy(number)),
        if (sms.people.contactOf(number) == null)
          (
            icon: Icons.person_add,
            label: 'Add to contacts',
            run: () => _push(EditPage(services: sms.services, number: number)),
          ),
      ]);

  /// Sends [message] again to those who did not get it.
  Future<void> retry(Message message) async {
    // A second tap would send, and cost, twice.
    if (!_retrying.add(message.id)) return;
    await attempt(_context, 'send the message', () async {
      for (final copy in message.copies) {
        if (copy.state == .failed) await sms.android.retry(copy.uri);
      }
    });
    await _conversation.reload();
    _retrying.remove(message.id);
  }

  /// Gets [message] from the network, where it still waits.
  Future<void> download(Message message) async {
    await attempt(
      _context,
      'download the message',
      () => sms.android.download(message.id),
    );
    await _conversation.reload();
  }

  /// Shows a picture, of which [bytes] are at hand. Other apps open the rest.
  Future<void> open(Attachment attachment, Uint8List? bytes) async {
    if (bytes != null) {
      return _push(
        PicturePage(
          attachment: attachment,
          bytes: bytes,
          onSave: () => save(attachment),
          onShare: () => _shareFile(attachment),
        ),
      );
    }
    final Attachment(:uri, :type, :name) = attachment;
    await attempt(
      _context,
      'open the file',
      () => sms.android.openFile(uri, type: type, name: name),
    );
  }

  /// Copies [attachment] to where the user chooses.
  Future<void> save(Attachment attachment) =>
      attempt(_context, 'save the file', () async {
        final Attachment(:uri, :type, :name) = attachment;
        final android = sms.services.android;
        final bytes = await android.readBytes(uri);
        if (bytes == null) {
          throw PlatformException(
            code: 'not_found',
            message: 'It is no longer on this phone.',
          );
        }
        final isSaved = await android.saveDocument(name, type, bytes);
        if (isSaved && _context.mounted) showToast(_context, 'Saved');
      });

  /// Offers what one can do with the whole message.
  Future<void> openMenu(Message message) {
    final text = message.text;
    return showActions(_context, [
      if (text.isNotEmpty) ...[
        (icon: Icons.copy, label: 'Copy text', run: () => copy(text)),
        (
          icon: Icons.share,
          label: 'Share text',
          run: () => _share(() => sms.android.share(text: text)),
        ),
      ],
      for (final attachment in message.attachments) ...[
        (
          icon: Icons.save_alt,
          label: 'Save ${attachment.name}',
          run: () => save(attachment),
        ),
        (
          icon: Icons.share,
          label: 'Share ${attachment.name}',
          run: () => _shareFile(attachment),
        ),
      ],
      if (message.download == null)
        (icon: Icons.forward, label: 'Forward', run: () => _forward(message)),
      (
        icon: Icons.info_outline,
        label: 'Details',
        run: () => showDetails(_context, sms, message, _conversation.numbers),
      ),
      // Android lets only the default app delete.
      if (sms.access.isDefault)
        (icon: Icons.delete, label: 'Delete', run: () => _delete(message)),
    ]);
  }

  Future<void> _share(Future<void> Function() share) =>
      attempt(_context, 'share it', share);

  Future<void> _shareFile(Attachment attachment) {
    final Attachment(:uri, :type, :name) = attachment;
    return _share(() => sms.android.share(uri: uri, type: type, name: name));
  }

  void _forward(Message message) => _push(
    NewMessagePage(
      sms: sms,
      text: message.text,
      files: [
        for (final Attachment(:uri, :type, :name) in message.attachments)
          (uri: uri, info: FileInfo(type: type, name: name, size: -1)),
      ],
    ),
  );

  Future<void> _delete(Message message) async {
    final sure = await confirmDestructive(
      _context,
      title: 'Delete this message?',
      message: 'It is removed from this phone for good.',
    );
    if (!sure || !_context.mounted) return;
    await attempt(
      _context,
      'delete the message',
      () => sms.store.deleteMessages([message]),
    );
    await _conversation.reload();
  }

  void _push(Widget page) => Navigator.push(
    _context,
    MaterialPageRoute<void>(builder: (_) => page),
  ).ignore();
}
