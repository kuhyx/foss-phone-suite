import 'package:flutter_test/flutter_test.dart';
import 'package:suite_phone/calls/call_log_store.dart';
import 'package:suite_phone/calls/spam.dart';
import 'package:suite_phone/contacts/blocked_store.dart';

import '../support/fake_android.dart';

const _stranger = '+48158000100';

LoggedCall _call(
  int day, {
  String number = _stranger,
  CallKind kind = CallKind.missed,
  int seconds = 0,
  String name = '',
}) => LoggedCall(
  id: day,
  number: number,
  kind: kind,
  at: DateTime(2026, 12, day, 12),
  length: Duration(seconds: seconds),
  cachedName: name,
);

SpamReason? _reason(
  List<LoggedCall> calls, {
  String number = _stranger,
  SpamMarks marks = const SpamMarks(),
  List<String> blocked = const [],
  bool contact = false,
}) => SpamList(
  calls,
  marks: marks,
  blocked: blocked,
  isContact: (_) => contact,
).reasonFor(number);

void main() {
  test('one missed call may be a courier', () {
    expect(_reason([_call(1)]), isNull);
    expect(_reason([_call(1), _call(1)]), isNull);
  });

  test('calls on two days without a talk are spam', () {
    expect(_reason([_call(2), _call(1)]), SpamReason.insistent);
    expect(
      _reason([
        _call(2, kind: CallKind.rejected),
        _call(1, kind: CallKind.incoming, seconds: 10),
      ]),
      SpamReason.insistent,
    );
  });

  test('whoever you talked to, called or saved is not', () {
    final calls = [_call(3), _call(2)];
    expect(
      _reason([...calls, _call(1, kind: CallKind.incoming, seconds: 30)]),
      isNull,
    );
    expect(_reason([...calls, _call(1, kind: CallKind.outgoing)]), isNull);
    expect(_reason(calls, contact: true), isNull);
  });

  test('a blocked number or call is spam, also of a contact', () {
    expect(_reason([], blocked: ['158 000 100']), SpamReason.blocked);
    expect(
      _reason([_call(1, kind: CallKind.blocked)], contact: true),
      SpamReason.blocked,
    );
  });

  test('the network may name a call as spam', () {
    expect(_reason([_call(1, name: 'Możliwy SPAM')]), SpamReason.named);
    expect(_reason([_call(1, name: 'Próba oszustwa')]), SpamReason.named);
    expect(_reason([_call(1, name: 'BIURO OBSLUGI')]), isNull);
  });

  test('the neighbours of a marked or blocked number are spam', () {
    const marks = SpamMarks(spam: {'158000177'});
    expect(_reason([_call(1)], marks: marks), SpamReason.series);
    expect(_reason([_call(1)], blocked: ['158000177']), SpamReason.series);
    expect(_reason([_call(1)], marks: marks, contact: true), isNull);
    expect(_reason([_call(1)], blocked: ['158000200']), isNull);
    // Service codes have no neighbours.
    expect(_reason([], number: '80812', blocked: ['80899']), isNull);
  });

  test('your own word counts most', () {
    expect(
      _reason([], marks: const SpamMarks(spam: {'158000100'}), contact: true),
      SpamReason.marked,
    );
    expect(
      _reason(
        [_call(2), _call(1)],
        marks: const SpamMarks(safe: {'158000100'}),
        blocked: [_stranger],
      ),
      isNull,
    );
  });

  test('a hidden number is never spam', () {
    expect(
      _reason([_call(2, number: ''), _call(1, number: '')], number: ''),
      isNull,
    );
  });

  test('every reason is told in words', () {
    for (final reason in SpamReason.values) {
      expect(reason.words, endsWith('.'));
    }
  });

  group('SpamStore', () {
    late FakeAndroid android;
    late SpamStore store;

    setUp(() {
      android = FakeAndroid();
      store = SpamStore(android);
    });

    test('reads the block list only as the phone app', () async {
      android.tables[blockedUri] = [
        {'_id': 1, 'original_number': _stranger},
      ];
      Future<SpamReason?> reason() async =>
          (await store.list([], isContact: (_) => false)).reasonFor(_stranger);
      android.isDialer = false;
      expect(await reason(), isNull);
      android.isDialer = true;
      expect(await reason(), SpamReason.blocked);
      expect(SpamReason.blocked.label, 'Spam');
      expect(SpamReason.series.label, 'Suspected spam');
      android.failing.add('query');
      expect(await reason(), isNull);
    });

    test('keeps the last word on a number', () async {
      await store.mark(_stranger, spam: true);
      expect((await store.marks()).spam, {'158000100'});
      await store.mark('158 000 100', spam: false);
      final marks = await store.marks();
      expect(marks.spam, isEmpty);
      expect(marks.safe, {'158000100'});
    });
  });
}
