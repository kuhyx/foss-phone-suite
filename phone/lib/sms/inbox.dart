import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:suite_phone/sms/message.dart';
import 'package:suite_phone/sms/message_store.dart';
import 'package:suite_phone/sms/sms_prefs.dart';

/// The conversations as the list shows them.
class Inbox extends ChangeNotifier {
  new(this._store, this._prefs);

  final MessageStore _store;
  final SmsPrefs _prefs;
  Map<int, Thread> _threads = const {};
  Future<void>? _running;
  var _again = false;

  bool loaded = false;
  String? error;

  /// Pinned ones first, then the newest. Android keeps empty conversations;
  /// they are worth showing only for the text waiting in them.
  List<Thread> get threads {
    final shown = _threads.values.where(
      (thread) => thread.count > 0 || _prefs.draft(thread.id).isNotEmpty,
    );
    return [
      ...shown.where((thread) => _prefs.isPinned(thread.id)),
      ...shown.where((thread) => !_prefs.isPinned(thread.id)),
    ];
  }

  Thread? byId(int id) => _threads[id];

  /// Reads the list again. Asked while it is being read, it reads once more
  /// afterwards, because the news may have come too late for the first time.
  Future<void> reload() {
    if (_running != null) _again = true;
    return _running ??= _reload();
  }

  Future<void> _reload() async {
    do {
      _again = false;
      try {
        _threads = {
          for (final thread in await _store.threads()) thread.id: thread,
        };
        error = null;
        loaded = true;
      } on PlatformException catch (e) {
        error = e.message ?? e.code;
      }
    } while (_again);
    _running = null;
    notifyListeners();
  }
}
