import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:suite_phone/sms/inbox.dart';
import 'package:suite_phone/sms/message_store.dart';
import 'package:suite_phone/sms/sms_prefs.dart';

import 'support/bench.dart';

void main() {
  late Bench bench;
  late SmsPrefs prefs;
  late Inbox inbox;

  setUp(() {
    bench = Bench();
    prefs = SmsPrefs(bench.sms);
    inbox = Inbox(MessageStore(bench.android), prefs);
  });

  List<int> shown() => [for (final thread in inbox.threads) thread.id];

  test('pinned conversations come first, then the newest', () async {
    bench.messages
      ..addThread(1, [anna], date: DateTime(2026, 12), snippet: 'Hi')
      ..addThread(2, [jan], date: DateTime(2026, 12, 2), snippet: 'Hi')
      ..addThread(3, [anna, jan], date: DateTime(2026, 12, 3), snippet: 'Hi');
    await inbox.reload();
    expect(shown(), [3, 2, 1]);
    await prefs.pin(1, on: true);
    expect(shown(), [1, 3, 2]);
  });

  test('an empty conversation shows only with a text waiting in it', () async {
    bench.messages.addThread(1, [anna], count: 0);
    await inbox.reload();
    expect(shown(), isEmpty);
    expect(inbox.byId(1), isNotNull);
    await prefs.setDraft(1, 'Hi');
    expect(shown(), [1]);
  });

  test('news during a reading are read as well', () async {
    final slow = Completer<void>();
    bench.android.waitFor['query'] = slow.future;
    bench.messages.addThread(1, [anna], snippet: 'Hi');
    var told = 0;
    inbox.addListener(() => told++);
    final first = inbox.reload();
    final second = inbox.reload();
    // Comes after the first reading has begun, so that it may miss it.
    bench.messages.addThread(2, [jan], snippet: 'Hi');
    slow.complete();
    await Future.wait([first, second]);
    expect(shown(), unorderedEquals([1, 2]));
    expect(
      bench.messages.queries.where((q) => q.contains('conversations')),
      hasLength(2),
    );
    expect(told, 1);
  });

  test('a failure is told and leaves the list as it was', () async {
    bench.messages.addThread(1, [anna], snippet: 'Hi');
    await inbox.reload();
    bench.android.failing.add('query');
    await inbox.reload();
    expect(inbox.error, 'query failed');
    expect(shown(), [1]);
    bench.android.failing.clear();
    await inbox.reload();
    expect(inbox.error, isNull);
  });
}
