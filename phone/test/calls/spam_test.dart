import 'package:flutter_test/flutter_test.dart';
import 'package:suite_phone/calls/call_log_store.dart';
import 'package:suite_phone/calls/ratings.dart';
import 'package:suite_phone/calls/spam.dart';
import 'package:suite_phone/contacts/blocked_store.dart';

import '../support/fake_android.dart';
import '../support/rating_page.dart';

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

final _now = DateTime(2026, 12, 29);

/// What odebractelefon.pl says about [_stranger].
Map<String, Rating> _rated(String page) => {
  '158000100': Rating.parse(page, '158000100', _now),
};

const _badNear = ['158000101', '158000102', '158000103'];

SpamReason? _reason(
  List<LoggedCall> calls, {
  String number = _stranger,
  SpamMarks marks = const SpamMarks(),
  List<String> blocked = const [],
  bool contact = false,
  Map<String, Rating> ratings = const {},
}) => SpamList(
  calls,
  ratings: ratings,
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

  test('others know a stranger who calls for the first time', () {
    final rated = _reason([], ratings: _rated(ratingPage(bad: 9, good: 1)))!;
    expect(rated.label, 'Suspected spam');
    expect(
      rated.words,
      '9 of 10 ratings on odebractelefon.pl are bad, mostly "Telemarketer".',
    );
    final unnamed = _rated(ratingPage(bad: 2, kind: ''));
    expect(_reason([], ratings: unnamed)!.words, endsWith('are bad.'));
    final near = _rated(ratingPage(badNear: _badNear));
    expect(_reason([], ratings: near), SpamReason.neighbours);
    final firm = _rated(ratingPage(good: 5, badNear: _badNear));
    expect(_reason([], ratings: firm), isNull);
  });

  test('what you know outweighs the ratings of others', () {
    final ratings = _rated(ratingPage(bad: 9));
    final talk = _call(1, kind: CallKind.incoming, seconds: 30);
    expect(_reason([talk], ratings: ratings), isNull);
    expect(_reason([], ratings: ratings, contact: true), isNull);
    const safe = SpamMarks(safe: {'158000100'});
    expect(_reason([], ratings: ratings, marks: safe), isNull);
    // The same digits in another country are another number.
    expect(_reason([], ratings: ratings, number: '+49158000100'), isNull);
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

    group('asks others', () {
      late RatingStore ratings;

      setUp(() async {
        ratings = RatingStore(android);
        await ratings.want(on: true);
        for (final digits in ['158000100', '158000200', '158000300']) {
          android.pages['$ratingSite$digits'] = ratingPage(bad: 9);
        }
      });

      Future<Set<String>> asked(
        List<LoggedCall> calls, {
        bool? contact = false,
      }) async {
        final list = await store.list(calls, isContact: (_) => contact);
        await store.rate(list, calls.map((call) => call.number), _now);
        return (await ratings.all()).keys.toSet();
      }

      test('about every stranger once', () async {
        expect(
          await asked([
            _call(3),
            _call(2, number: '158 000 100'),
            _call(1, number: '158000200'),
          ]),
          {'158000100', '158000200'},
        );
        expect(android.log.where((l) => l.startsWith('fetch')), hasLength(2));
        final list = await store.list([], isContact: (_) => false);
        expect(list.reasonFor(_stranger)!.words, startsWith('9 of 9'));
      });

      test('never about a number you know, or one from abroad', () async {
        await store.mark('158000200', spam: true);
        await store.mark('158000300', spam: false);
        expect(
          await asked([
            _call(6, kind: CallKind.outgoing),
            _call(5, number: '158000200'),
            _call(4, number: '158000300'),
            _call(3, number: '158000400', kind: CallKind.blocked),
            _call(2, number: '+49158000100'),
            _call(1, number: ''),
          ]),
          isEmpty,
        );
        expect(await asked([_call(1)], contact: true), isEmpty);
        expect(android.log.join(), isNot(contains('fetch')));
      });

      test('never while the contacts cannot be read', () async {
        expect(await asked([_call(1)], contact: null), isEmpty);
        expect(android.log.join(), isNot(contains('fetch')));
      });

      test('and stops without the internet', () async {
        android.pages.clear();
        await asked([_call(2), _call(1, number: '158000200')]);
        expect(android.log.where((l) => l.startsWith('fetch')), hasLength(1));
      });
    });
  });
}
