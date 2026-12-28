import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:suite_phone/sms/message.dart';
import 'package:suite_phone/sms/sms.dart';

/// The messages of one conversation, as many as were asked for so far.
class Conversation extends ChangeNotifier {
  new(this._sms, this.threadId, this.numbers, {this.around});

  static const _page = 50;

  final Sms _sms;
  final int threadId;

  /// Everyone in it except the user.
  final List<String> numbers;

  /// Reach back at least to the messages of this time.
  final DateTime? around;

  /// Newest first.
  List<Message> messages = const [];
  bool loaded = false;
  String? error;

  /// There is nothing older than [messages].
  bool complete = false;

  int? _limit;
  Future<void>? _running;
  var _again = false;
  var _growing = false;
  final _markedRead = <String>{};

  bool get isGroup => numbers.length > 1;

  /// Reads the messages again. Asked while they are being read, it reads once
  /// more afterwards, because the news may have come too late the first time.
  Future<void> reload() {
    if (_running != null) _again = true;
    return _running ??= _reload();
  }

  Future<void> _reload() async {
    do {
      _again = false;
      try {
        final limit = _limit ??= _page + await _newerThanAround();
        messages = await _sms.store.messages(
          threadId,
          limit: limit,
          isGroup: isGroup,
        );
        // Counted in rows as the limit is: a text to a group takes several.
        complete =
            messages.fold(0, (sum, message) => sum + message.copies.length) <
            limit;
        error = null;
        loaded = true;
      } on PlatformException catch (e) {
        error = e.message ?? e.code;
      }
    } while (_again);
    _running = null;
    // The page may be closed by now.
    if (hasListeners) notifyListeners();
  }

  Future<int> _newerThanAround() async =>
      around == null ? 0 : await _sms.store.countSince(threadId, around!);

  /// Loads the messages before the oldest one.
  Future<void> older() async {
    if (!loaded || complete || _growing) return;
    _growing = true;
    _limit = _limit! + _page;
    await reload();
    _growing = false;
  }

  /// Marks everything read and removes the notification. Without [always] only
  /// when there are unread messages it was not tried for yet: one that stays
  /// unread must not keep this and Android's news about it going forever.
  /// Google Messages, while linked, is asked only when something is unread.
  Future<void> markRead({bool always = false}) async {
    final unread = [
      for (final message in messages)
        if (message.unread) message.id,
    ];
    if (!always && _markedRead.containsAll(unread)) return;
    if (_sms.access.linked && unread.isEmpty) return;
    _markedRead.addAll(unread);
    try {
      await _sms.edits.markRead(threadId);
    } on PlatformException {
      // Nothing the user could do; opening the conversation tries again.
    }
  }
}
