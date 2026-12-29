import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:suite_phone/sms/message.dart';
import 'package:suite_phone/sms/message_store.dart';

import '../support/fake_android.dart';
import 'support/messages.dart';

void main() {
  final now = DateTime(2026, 12, 23, 12);
  late FakeAndroid android;
  late FakeMessages phone;
  late MessageStore store;

  setUp(() {
    android = FakeAndroid();
    phone = FakeMessages(android);
    store = MessageStore(android, now: () => now);
  });

  test('lists conversations with their people, newest first', () async {
    phone
      ..addThread(1, ['111'], date: DateTime(2026), snippet: 'old')
      ..addThread(2, ['222', '333'], snippet: 'new', unread: true);
    final threads = await store.threads();
    expect(threads.map((thread) => thread.id), [2, 1]);
    expect(threads.first.numbers, ['222', '333']);
    expect(threads.first.isGroup, isTrue);
    expect(threads.first.unread, isTrue);
    expect(threads.last.snippet, 'old');
    expect(threads.last.unread, isFalse);
  });

  group('a conversation has failed', () {
    final old = now.subtract(const Duration(hours: 1));

    Future<bool> failed() async => (await store.threads()).single.failed;

    test('with a text that was not sent', () async {
      phone
        ..addThread(1, ['111'], snippet: 'Hi')
        ..addSms(1, 'Hi', type: 5);
      expect(await failed(), isTrue);
    });

    test('with an MMS that was not sent', () async {
      phone
        ..addThread(1, ['111'], snippet: 'Hi')
        ..addMms(1, [('text/plain', 'Hi')], box: 5, messageType: 128);
      expect(await failed(), isTrue);
    });

    test('with one that is stuck, but not while it is sent', () async {
      phone
        ..addThread(1, ['111'], snippet: 'Hi')
        ..addSms(1, 'Hi', type: 4, date: now)
        ..addMms(1, [('text/plain', 'Hi')], box: 4, date: now);
      expect(await failed(), isFalse);
      phone.addSms(1, 'Hi', type: 6, date: old);
      expect(await failed(), isTrue);
      phone.sms.clear();
      phone.addMms(1, [('text/plain', 'Hi')], box: 4, date: old);
      expect(await failed(), isTrue);
    });

    test('but not because Android counts errors of sent chats', () async {
      phone
        ..addThread(1, ['111'], snippet: 'Hej', count: 3, errors: 2)
        ..addMms(1, [('text/plain', 'Hej')], box: 2, messageType: 128);
      expect(await failed(), isFalse);
    });
  });

  test('a conversation is empty without messages, whatever Android counted, '
      'but not with an empty text', () async {
    phone.addThread(1, ['111'], count: 2);
    expect((await store.threads()).single.count, 0);
    phone.addSms(1, '');
    expect((await store.threads()).single.count, 2);
  });

  group('the snippet of an MMS', () {
    Future<String> snippetOf(List<(String, String)> parts) async {
      phone
        ..addThread(1, ['111'])
        ..addMms(1, parts);
      return (await store.threads()).single.snippet;
    }

    test('is its text', () async {
      expect(
        await snippetOf([('image/png', 'a.png'), ('text/plain', 'Look')]),
        'Look',
      );
      phone.queries.clear();
      expect((await store.threads()).single.snippet, 'Look');
      expect(
        phone.queries.where((query) => query.contains('mms/part')),
        isEmpty,
        reason: 'The text was kept.',
      );
    });

    test('or says what is in it', () async {
      expect(await snippetOf([('image/png', 'a.png')]), 'Picture');
    });

    test('or names the file', () async {
      expect(await snippetOf([('text/x-vcard', 'me.vcf')]), 'me.vcf');
    });

    test('or counts the files', () async {
      expect(
        await snippetOf([('image/png', 'a'), ('image/png', 'b')]),
        '2 files',
      );
    });

    test('or says MMS when it is empty', () async {
      expect(await snippetOf([]), 'MMS');
    });

    test('announces one that is not downloaded', () async {
      phone
        ..addThread(1, ['111'])
        ..addMms(1, [], messageType: 130);
      expect((await store.threads()).single.snippet, 'New MMS');
    });

    test('is empty when the message is gone', () async {
      phone.addThread(1, ['111']);
      expect((await store.threads()).single.snippet, '');
    });

    test('is the subject in the right letters', () async {
      phone.addThread(1, ['111'], snippet: 'Å\u0082Ã³dÅº');
      phone.threads.single['snippet_cs'] = 106;
      expect((await store.threads()).single.snippet, 'łódź');
      phone.threads.single['snippet'] = 'łódź';
      expect((await store.threads()).single.snippet, 'łódź');
    });
  });

  test('merges SMS and MMS of a conversation, newest first', () async {
    phone
      ..addSms(1, 'one', date: DateTime(2026, 12, 23, 9))
      ..addMms(1, [('text/plain', 'two')], date: DateTime(2026, 12, 23, 10))
      ..addSms(1, 'three', date: DateTime(2026, 12, 23, 11), unread: true)
      ..addSms(2, 'other');
    final all = await store.messages(1, limit: 10);
    expect(all.map((message) => message.text), ['three', 'two', 'one']);
    expect(all.first.unread, isTrue);
    expect(all[1].isMms, isTrue);
    final page = await store.messages(1, limit: 2);
    expect(page.map((message) => message.text), ['three', 'two']);
  });

  test('knows how far each SMS got', () async {
    void add(int minute, int type, {int status = -1, int error = 0}) =>
        phone.addSms(
          1,
          '$minute',
          type: type,
          status: status,
          error: error,
          date: now.subtract(Duration(minutes: minute)),
        );
    add(1, 1);
    add(2, 2);
    add(3, 2, status: 0);
    add(4, 2, status: 64);
    add(5, 5, error: 4);
    add(6, 4);
    add(20, 4);
    final all = await store.messages(1, limit: 10);
    expect(all.map((message) => message.state), [
      MessageState.received,
      MessageState.sent,
      MessageState.delivered,
      MessageState.undelivered,
      MessageState.failed,
      MessageState.sending,
      MessageState.failed,
    ]);
    expect(all[4].error, 4);
    expect(all.first.mine, isFalse);
    expect(all[1].mine, isTrue);
  });

  test('shows one text to several people once, with the worst state', () async {
    phone
      ..addSms(1, 'hi all', from: '111', type: 2)
      ..addSms(1, 'hi all', from: '222', type: 5, error: 2)
      ..addSms(1, 'hi all', from: '333', type: 2)
      ..addSms(1, 'hi all', from: '444');
    final all = await store.messages(1, limit: 10, isGroup: true);
    expect(all, hasLength(2));
    final sent = all.singleWhere((message) => message.mine);
    expect(sent.copies.map((copy) => copy.number), ['333', '222', '111']);
    expect(sent.state, MessageState.failed);
    expect(sent.error, 2);
  });

  test('reads the parts and the sender of an MMS', () async {
    phone.addMms(
      1,
      [
        ('application/smil', 'smil.xml'),
        ('text/plain', 'Look'),
        ('image/jpeg', 'a.jpg'),
        ('text/plain', 'at this'),
        ('audio/amr', ''),
      ],
      sender: '222',
      subject: 'Trip',
    );
    final message = (await store.messages(1, limit: 5, isGroup: true)).single;
    expect(message.text, 'Look\nat this');
    expect(message.subject, 'Trip');
    expect(message.number, '222');
    expect(message.attachments.first.isPicture, isTrue);
    expect(message.attachments.first.uri, startsWith('content://mms/part/'));
    expect(message.attachments.last.name, 'File');
    expect(message.simId, 1);

    phone.queries.clear();
    await store.messages(1, limit: 5, isGroup: true);
    expect(phone.queries.where((query) => query.contains('/addr')), isEmpty);
  });

  test('keeps a text file apart from the words of an MMS', () async {
    void name(Map<String, Object?> columns) => phone.parts.last.addAll(columns);
    phone.addMms(1, [('text/plain', 'Look')]);
    name({'name': 'text.txt', 'cl': 'text.txt', 'cd': 'attachment'});
    final id = phone.mms.last['_id'];
    // As this app sends it, and as others may mark it.
    for (final columns in [
      {'name': 'list.txt', 'cl': 'file0.txt'},
      {'name': 'notes.txt', 'cl': 'x', 'cd': 'attachment', 'fn': 'notes.txt'},
    ]) {
      phone.parts.add({
        '_id': 900 + phone.parts.length,
        'mid': id,
        'ct': 'text/plain',
        'text': 'milk',
        ...columns,
      });
    }
    final message = (await store.messages(1, limit: 5)).single;
    expect(message.text, 'Look');
    expect(message.attachments.map((file) => file.name), [
      'list.txt',
      'notes.txt',
    ]);
    expect(message.attachments.first.type, 'text/plain');
  });

  test('knows how far each MMS got', () async {
    void add(int minute, int box) => phone.addMms(
      1,
      [('text/plain', '$minute')],
      box: box,
      date: now.subtract(Duration(minutes: minute)),
    );
    add(1, 2);
    add(2, 4);
    add(3, 5);
    add(30, 4);
    phone.mms.first['date'] = 0;
    final all = await store.messages(1, limit: 10);
    expect(all.map((message) => message.state), [
      MessageState.sending,
      MessageState.failed,
      MessageState.failed,
      MessageState.sent,
    ]);
  });

  test('knows where an announced MMS is', () async {
    final expires = DateTime(2026, 12, 30);
    for (final (i, st) in [0, 129, 130, 135].indexed) {
      phone.addMms(
        1,
        [],
        messageType: 130,
        st: st,
        date: DateTime(2026, 12, 23, 9 - i),
        expires: expires,
        size: 2048,
      );
    }
    final all = await store.messages(1, limit: 10);
    expect(all.map((message) => message.download), DownloadState.values);
    expect(all.first.expires, expires);
    expect(all.first.size, 2048);
  });

  test('keeps when and on which SIM a message was sent', () async {
    final sent = DateTime(2026, 12, 23, 9);
    phone.addSms(1, 'x', sentDate: sent, sim: 3);
    final message = (await store.messages(1, limit: 1)).single;
    expect(message.sentDate, sent);
    expect(message.simId, 3);
  });

  test('counts the messages since a moment', () async {
    phone
      ..addSms(1, 'a', date: DateTime(2026, 12, 23, 8))
      ..addSms(1, 'b', date: DateTime(2026, 12, 23, 9))
      ..addMms(1, [], date: DateTime(2026, 12, 23, 10));
    expect(await store.countSince(1, DateTime(2026, 12, 23, 9)), 2);
  });

  group('search', () {
    test('finds texts of SMS and MMS in any case', () async {
      phone
        ..addSms(1, 'ŁÓDŹ jutro')
        ..addSms(2, 'Kraków')
        ..addMms(3, [
          ('text/plain', 'jadę do Łódź'),
        ], date: DateTime(2026, 12, 24));
      final found = await store.search(' łódź ');
      expect(found.map((message) => message.threadId), [3, 1]);
    });

    test('takes % and _ as they are', () async {
      phone
        ..addSms(1, '50% off')
        ..addSms(2, '500 off');
      final found = await store.search('0%');
      expect(found.single.text, '50% off');
      expect(await store.search('zzz'), isEmpty);
    });
  });

  test('marks a conversation read and unread', () async {
    await store.markRead(1);
    expect(android.batches.single.$1, 'mms-sms');
    expect(android.ops.single.uri, 'content://mms-sms/conversations/1');
    expect(android.ops.single.values, {'read': 1, 'seen': 1});
    android.batches.clear();

    expect(await store.markUnread(1), isFalse);
    final id = phone.addSms(1, 'a');
    phone.addSms(1, 'b', type: 2, date: DateTime(2026, 12, 24));
    expect(await store.markUnread(1), isTrue);
    expect(android.batches.single.$1, 'sms');
    expect(android.ops.single.uri, 'content://sms/$id');
    android.batches.clear();

    phone.addMms(1, [], date: DateTime(2026, 12, 25));
    expect(await store.markUnread(1), isTrue);
    expect(android.batches.single.$1, 'mms');
  });

  test('deletes conversations and messages', () async {
    await store.deleteThreads([1, 2]);
    expect(android.ops.map((op) => op.uri), [
      'content://mms-sms/conversations/1',
      'content://mms-sms/conversations/2',
    ]);
    android.batches.clear();

    final group = [
      phone.addSms(1, 'hi', from: '1', type: 2),
      phone.addSms(1, 'hi', from: '2', type: 2),
    ];
    final mms = phone.addMms(1, []);
    await store.deleteMessages(await store.messages(1, limit: 9));
    expect(android.batches.map((batch) => batch.$1), ['sms', 'mms']);
    expect(android.ops.map((op) => op.uri), [
      'content://sms/${group.last}',
      'content://sms/${group.first}',
      'content://mms/$mms',
    ]);
  });

  test('knows who can be answered', () {
    expect(canAnswer(['+48 600 100 200', '997']), isTrue);
    expect(canAnswer(['InPost']), isFalse);
    expect(canAnswer(['600100200', 'Żabka']), isFalse);
    expect(canAnswer(['']), isFalse);
    expect(canAnswer([]), isFalse);
  });

  test('a refusal of Android reaches the page as it is', () async {
    android.failing.add('query');
    final refused = throwsA(isA<PlatformException>());
    await expectLater(store.threads(), refused);
    await expectLater(store.messages(7, limit: 50), refused);
    await expectLater(store.countSince(7, now), refused);
    await expectLater(store.search('hi'), refused);
  });
}
