import 'dart:async';

import 'package:suite_phone/app/services.dart';
import 'package:suite_phone/sms/drafts.dart';
import 'package:suite_phone/sms/edits.dart';
import 'package:suite_phone/sms/inbox.dart';
import 'package:suite_phone/sms/message_store.dart';
import 'package:suite_phone/sms/outgoing.dart';
import 'package:suite_phone/sms/people.dart';
import 'package:suite_phone/sms/relay/relay_android.dart';
import 'package:suite_phone/sms/sms_access.dart';
import 'package:suite_phone/sms/sms_android.dart';
import 'package:suite_phone/sms/sms_prefs.dart';

/// What the pages of Messages work with.
class Sms {
  new(this.services, this.android, this.relay)
    : store = MessageStore(services.android),
      prefs = SmsPrefs(android),
      people = People(services.directory),
      access = SmsAccess(services.android, android, relay);

  final Services services;
  final SmsAndroid android;
  final RelayAndroid relay;
  final MessageStore store;
  final SmsPrefs prefs;
  final People people;
  final SmsAccess access;
  late final outgoing = Outgoing(this);
  late final edits = Edits(this);
  late final inbox = Inbox(store, prefs);
  late final drafts = Drafts(prefs);

  int? _open;
  int? _announced;
  var _visible = true;

  /// Settings and permissions, which every page needs first.
  Future<void> prepare() async {
    await prefs.load();
    await access.check();
  }

  /// Reads the conversations again, if that is allowed by now.
  Future<void> refresh() async {
    await access.check();
    if (access.canRead) await inbox.reload();
  }

  Future<void> becomeDefault() async {
    await access.becomeDefault();
    await refresh();
  }

  Future<void> allowReading() async {
    await access.allowReading();
    await refresh();
  }

  /// Everyone in a conversation of which only the id is known.
  Future<List<String>> numbersOf(int threadId) async {
    if (inbox.byId(threadId) == null) await inbox.reload();
    return inbox.byId(threadId)?.numbers ?? const [];
  }

  /// Whether the user is looking at this conversation.
  bool isOpen(int threadId) => _open == threadId;

  void enter(int threadId) {
    _open = threadId;
    _announce();
  }

  void leave(int threadId) {
    if (_open == threadId) _open = null;
    _announce();
  }

  /// The app came to the screen or left it.
  void setVisible({required bool visible}) {
    _visible = visible;
    _announce();
    if (!visible) unawaited(drafts.saveAll());
  }

  /// Android announces new messages of all conversations but this one.
  void _announce() {
    final thread = _visible ? _open : null;
    if (thread == _announced) return;
    _announced = thread;
    unawaited(android.setOpenThread(thread));
  }
}
