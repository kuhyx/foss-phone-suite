import 'package:suite_phone/sms/message.dart';
import 'package:suite_phone/sms/outgoing.dart';
import 'package:suite_phone/sms/sms.dart';

/// Changes stored messages: in Android's database while this is the default
/// app, and through Google Messages while it is linked.
class Edits {
  const new(this._sms);

  final Sms _sms;

  bool get _linked => _sms.access.linked;

  /// Marks a conversation as read and removes its notification.
  Future<void> markRead(int threadId) async {
    if (_linked) {
      await _sms.relay.markRead(await _sms.numbersOf(threadId));
    } else {
      await _sms.store.markRead(threadId);
    }
    await _sms.android.clearNotification(threadId);
  }

  /// Deletes conversations with everything kept for them.
  Future<void> deleteThreads(List<int> ids) async {
    if (!_linked) await _sms.store.deleteThreads(ids);
    for (final id in ids) {
      if (_linked) await _sms.relay.deleteThread(await _sms.numbersOf(id));
      await _sms.android.clearNotification(id);
      await _sms.drafts.forget(id);
    }
  }

  Future<void> deleteMessage(Message message) async => _linked
      ? await _sms.relay.deleteMessage(
          await _sms.numbersOf(message.threadId),
          date: message.date,
          text: message.text,
        )
      : await _sms.store.deleteMessages([message]);

  /// Sends [message] again to those who did not get it. Google Messages makes
  /// a new message of it, so that the failed one is still there.
  Future<void> sendAgain(Message message) async {
    for (final copy in message.copies) {
      if (copy.state != .failed) continue;
      if (_linked) {
        await _sms.outgoing.send(
          threadId: message.threadId,
          // An MMS does not say to whom it went: to everyone.
          numbers: copy.number.isEmpty
              ? await _sms.numbersOf(message.threadId)
              : [copy.number],
          text: message.text,
          files: filesOf(message),
        );
      } else {
        await _sms.android.retry(copy.uri);
      }
    }
  }
}
