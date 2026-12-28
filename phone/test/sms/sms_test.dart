import 'package:flutter_test/flutter_test.dart';
import 'package:suite_phone/app/services.dart';
import 'package:suite_phone/sms/sms.dart';

import 'support/bench.dart';

void main() {
  late Bench bench;
  late Sms sms;

  setUp(() {
    bench = Bench();
    bench.messages.addThread(7, [anna, jan]);
    sms = Sms(
      Services(bench.android, messaging: bench.messaging),
      bench.sms,
      bench.relay,
    );
  });

  /// The conversations Android was told not to announce.
  List<String> quiet() => [
    for (final line in bench.sms.log)
      if (line.startsWith('setOpenThread')) line.split(' ').last,
  ];

  group('numbers of a conversation', () {
    test('are looked up when the list was not read yet', () async {
      expect(await sms.numbersOf(7), [anna, jan]);
    });

    test('are looked up again for a new conversation', () async {
      await sms.refresh();
      bench.messages.addThread(8, [jan]);
      expect(await sms.numbersOf(8), [jan]);
    });

    test('do not need a reading when they are known', () async {
      await sms.refresh();
      bench.messages.queries.clear();
      expect(await sms.numbersOf(7), [anna, jan]);
      expect(bench.messages.queries, isEmpty);
    });

    test('are none for a deleted conversation', () async {
      expect(await sms.numbersOf(9), isEmpty);
    });
  });

  group('messages are not announced', () {
    test('for the conversation on the screen', () {
      sms.enter(7);
      expect(sms.isOpen(7), isTrue);
      sms.leave(7);
      expect(sms.isOpen(7), isFalse);
      expect(quiet(), ['7', 'null']);
    });

    test('for the one that covered another', () {
      sms
        ..enter(7)
        ..enter(8)
        // The page below hears late that it is covered.
        ..leave(7);
      expect(sms.isOpen(8), isTrue);
      expect(quiet(), ['7', '8']);
    });

    test('only while the app is on the screen', () {
      sms
        ..enter(7)
        ..setVisible(visible: false)
        ..setVisible(visible: true);
      expect(sms.isOpen(7), isTrue);
      expect(quiet(), ['7', 'null', '7']);
    });
  });

  test('leaving the app keeps what was typed', () async {
    await sms.prepare();
    sms.drafts.of(7).addText('Hi both');
    sms.setVisible(visible: false);
    await pumpEventQueue();
    expect(bench.sms.stored['draft.7'], 'Hi both');
  });

  test('nothing is read while that is not allowed', () async {
    bench = Bench(isDefault: false, canRead: false);
    sms = Sms(
      Services(bench.android, messaging: bench.messaging),
      bench.sms,
      bench.relay,
    );
    await sms.refresh();
    expect(sms.access.known, isTrue);
    expect(bench.messages.queries, isEmpty);
    expect(sms.inbox.loaded, isFalse);
  });
}
