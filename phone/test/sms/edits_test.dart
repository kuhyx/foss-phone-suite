import 'package:flutter_test/flutter_test.dart';
import 'package:suite_phone/app/services.dart';
import 'package:suite_phone/sms/message.dart';
import 'package:suite_phone/sms/sms.dart';

import 'support/bench.dart';

void main() {
  Future<(Bench, Sms)> group7({required bool isDefault}) async {
    final bench = Bench(isDefault: isDefault, isPaired: true);
    bench.messages
      ..addThread(7, [anna, jan])
      ..addThread(8, [jan]);
    bench.sms.stored.addAll({'draft.7': 'Hey', 'draft.9': 'Stays'});
    final sms = Sms(
      Services(bench.android, messaging: bench.messaging),
      bench.sms,
      bench.relay,
    );
    await sms.prepare();
    return (bench, sms);
  }

  Message message(List<Copy> copies) => Message(
    copies: copies,
    threadId: 7,
    date: DateTime(2026),
    text: 'Hello',
    attachments: const [
      Attachment(uri: 'content://p/1', type: 'image/png', name: 'a.png'),
    ],
  );

  test('the default app stays away from Google Messages', () async {
    final (bench, sms) = await group7(isDefault: true);
    await sms.edits.markRead(7);
    await sms.edits.deleteThreads([7]);
    await sms.edits.deleteMessage(
      message(const [Copy('content://sms/1', anna, .sent)]),
    );
    await sms.edits.sendAgain(
      message(const [
        Copy('content://sms/1', anna, .sent),
        Copy('content://sms/2', jan, .failed),
      ]),
    );
    expect(bench.relay.log, isEmpty);
    expect(bench.sms.log, contains('retry content://sms/2'));
    expect(bench.sms.log, isNot(contains('retry content://sms/1')));
    expect(bench.sms.stored, {'draft.9': 'Stays'});
  });

  test('Google Messages is told who is in the conversation', () async {
    final (bench, sms) = await group7(isDefault: false);
    await sms.edits.markRead(7);
    await sms.edits.deleteThreads([7, 8]);
    expect(bench.relay.log, [
      'markRead $anna,$jan',
      'deleteThread $anna,$jan',
      'deleteThread $jan',
    ]);
    expect(bench.sms.log.where((line) => line.startsWith('clear')), [
      'clearNotification 7',
      'clearNotification 7',
      'clearNotification 8',
    ]);
    expect(bench.sms.stored, {'draft.9': 'Stays'});
    expect(bench.android.ops, isEmpty);
  });

  test('it sends again only to those who got nothing', () async {
    final (bench, sms) = await group7(isDefault: false);
    await sms.edits.sendAgain(
      message(const [
        Copy('content://sms/1', anna, .sent),
        Copy('content://sms/2', jan, .failed),
      ]),
    );
    // An MMS has one state for everyone.
    await sms.edits.sendAgain(
      message(const [Copy('content://mms/1', '', .failed)]),
    );
    expect(bench.relay.log, [
      'send $jan "Hello" [image/jpeg a.jpg]',
      'send $anna,$jan "Hello" [image/jpeg a.jpg]',
    ]);
  });
}
