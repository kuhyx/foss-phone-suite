import 'package:flutter_test/flutter_test.dart';
import 'package:suite_phone/calls/ratings.dart';

import '../support/fake_android.dart';
import '../support/rating_page.dart';

final _now = DateTime(2026, 12, 29);

Rating _parse(String page) => Rating.parse(page, '450136731', _now);

void main() {
  test('only Polish numbers have a page', () {
    expect(polishNumber('+48 450 136 731'), '450136731');
    expect(polishNumber('0048450136731'), '450136731');
    expect(polishNumber('48450136731'), '450136731');
    expect(polishNumber('450 136 731'), '450136731');
    expect(polishNumber('+49 450136731'), isNull);
    expect(polishNumber('+450136731'), isNull);
    expect(polishNumber('112'), isNull);
    expect(polishNumber(''), isNull);
  });

  test('reads the ratings of a number', () {
    final rating = _parse(ratingPage(bad: 7, neutral: 1, good: 2));
    expect((rating.bad, rating.all), (7, 10));
    expect(rating.kind, 'Telemarketer');
    expect(rating.isBad, isTrue);
    expect(rating.nearBad, isFalse);
  });

  test('one bad rating alone may be a grudge', () {
    expect(_parse(ratingPage(bad: 1)).isBad, isFalse);
    expect(_parse(ratingPage(bad: 2)).isBad, isTrue);
    expect(_parse(ratingPage(bad: 2, good: 2)).isBad, isFalse);
  });

  test('bad neighbours count from three on, in the same hundred', () {
    List<String> near(int count, [String from = '4501367']) => [
      for (var i = 0; i < count; i++) '$from${10 + i}',
    ];
    Rating rate(List<String> bad, [List<String> good = const []]) =>
        _parse(ratingPage(badNear: bad, goodNear: good));
    expect(rate(near(3)).nearBad, isTrue);
    expect(rate(near(3)).isBad, isFalse);
    expect(rate(near(2)).nearBad, isFalse);
    expect(rate(near(12, '4501368')).nearBad, isFalse);
    expect(rate(near(3), ['450136750']).nearBad, isTrue);
    expect(rate(near(3), ['450136750', '450136751']).nearBad, isFalse);
  });

  test('bad neighbours confirm one bad rating, good ratings outweigh them', () {
    const near = ['450136710', '450136711', '450136712'];
    expect(_parse(ratingPage(bad: 1, badNear: near)).isBad, isTrue);
    final firm = _parse(ratingPage(good: 3, badNear: near));
    expect((firm.isBad, firm.nearBad), (false, false));
  });

  test('a page that looks different has no ratings', () {
    final rating = _parse('<html>Just a moment...</html>');
    expect((rating.all, rating.isBad, rating.nearBad), (0, false, false));
  });

  group('RatingStore', () {
    late FakeAndroid android;
    late RatingStore store;

    setUp(() {
      android = FakeAndroid();
      store = RatingStore(android);
    });

    test('asks nobody until the user agrees', () async {
      expect(await store.wanted(), isNull);
      await store.want(on: true);
      expect(await store.wanted(), isTrue);
      await store.want(on: false);
      expect(await store.wanted(), isFalse);
    });

    test('asks once a week and remembers the answer', () async {
      await store.want(on: true);
      android.pages['${ratingSite}450136731'] = ratingPage(bad: 10);
      final asked = (await store.ask('450136731', _now))!;
      expect(asked.bad, 10);
      final kept = (await store.all())['450136731']!;
      expect(kept.line, asked.line);
      expect((kept.bad, kept.all, kept.kind), (10, 10, 'Telemarketer'));
      android.pages['${ratingSite}450136731'] = ratingPage(bad: 11);
      Future<int> badAfter(int days) async =>
          (await store.ask('450136731', _now.add(Duration(days: days))))!.bad;
      expect(await badAfter(6), 10);
      expect(await badAfter(8), 11);
      await store.keepOnly({'450136731'});
      expect(await store.all(), hasLength(1));
      await store.keepOnly({'1'});
      expect(await store.all(), isEmpty);
    });

    test('without a yes nothing is asked, a no forgets', () async {
      android.pages['${ratingSite}450136731'] = ratingPage(bad: 10);
      expect(await store.ask('450136731', _now), isNull);
      await store.want(on: true);
      expect(await store.ask('450136731', _now), isNotNull);
      await store.want(on: false);
      expect(await store.all(), isEmpty);
      expect(await store.ask('450136731', _now), isNull);
      expect(android.log.where((line) => line.startsWith('fetch')).length, 1);
    });

    test('knows nothing without the internet', () async {
      await store.want(on: true);
      expect(await store.ask('450136731', _now), isNull);
      expect(await store.all(), isEmpty);
    });
  });
}
