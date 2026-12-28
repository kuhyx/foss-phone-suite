import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:suite_phone/sms/outgoing.dart';
import 'package:suite_phone/sms/relay/relay_android.dart';
import 'package:suite_phone/sms/sms_prefs.dart';

/// What is typed and attached in a conversation but not sent yet.
class Draft extends ChangeNotifier {
  new(String text) : field = TextEditingController(text: text) {
    field.addListener(notifyListeners);
  }

  final TextEditingController field;
  List<OutgoingFile> files = const [];

  /// While Android takes the message, nothing in it may change.
  bool sending = false;

  bool get isEmpty => field.text.trim().isEmpty && files.isEmpty;

  /// What went wrong last, shown next to the text. A message at the bottom
  /// of the screen would cover the buttons to try again with.
  String? problem;
  String? _problemCode;

  /// The text can go as a plain SMS, past Google Messages that is out of
  /// reach.
  bool get canGoPlain =>
      problem != null && files.isEmpty && plainInstead(_problemCode);

  /// Runs [action] and keeps why Android refused it.
  Future<bool> attempt(String what, Future<void> Function() action) async {
    try {
      await action();
      return true;
    } on PlatformException catch (e) {
      problem = 'Could not $what. ${e.message ?? 'Try again.'}';
      _problemCode = e.code;
      notifyListeners();
      return false;
    }
  }

  void forgetProblem() {
    problem = null;
    notifyListeners();
  }

  /// Runs [action] and empties the draft when that worked. A second call
  /// meanwhile, also from another page of the conversation, does nothing.
  Future<bool> send(Future<void> Function() action) async {
    if (isEmpty || sending) return false;
    sending = true;
    forgetProblem();
    try {
      if (!await attempt('send the message', action)) return false;
      clear();
      return true;
    } finally {
      sending = false;
      notifyListeners();
    }
  }

  /// Puts [text] behind what is already there.
  void addText(String text) {
    if (text.isEmpty) return;
    final old = field.text;
    final all = old.trim().isEmpty ? text : '$old\n$text';
    field.value = TextEditingValue(
      text: all,
      selection: TextSelection.collapsed(offset: all.length),
    );
  }

  void addFiles(List<OutgoingFile> more) {
    files = [...files, ...more];
    notifyListeners();
  }

  void removeFile(OutgoingFile file) {
    files = [...files]..remove(file);
    notifyListeners();
  }

  void clear() {
    problem = null;
    files = const [];
    field.clear();
    notifyListeners();
  }
}

/// One draft for each conversation, shared by every page that shows it.
class Drafts {
  new(this._prefs);

  final SmsPrefs _prefs;
  final _all = <int, Draft>{};

  Draft of(int threadId) => _all[threadId] ??= Draft(_prefs.draft(threadId));

  /// Texts outlive the app; attached files last until it is closed.
  Future<void> save(int threadId) =>
      _prefs.setDraft(threadId, of(threadId).field.text);

  Future<void> saveAll() async {
    // Another conversation may be opened while these are written.
    for (final threadId in [..._all.keys]) {
      await save(threadId);
    }
  }

  Future<void> forget(int threadId) async {
    _all[threadId]?.clear();
    await _prefs.forget(threadId);
  }
}
