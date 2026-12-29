import 'package:flutter/services.dart';
import 'package:suite_phone/app/android.dart';
import 'package:suite_phone/contacts/fold.dart';

/// Where people rate the numbers that called them. A number's page is this
/// and its nine digits.
const ratingSite = 'https://www.odebractelefon.pl/numer-telefonu/';

/// The nine digits of a Polish number, null for any other.
String? polishNumber(String number) =>
    RegExp(r'^(?:\+48|0048|48)?(\d{9})$').firstMatch(digitsOf(number))?[1];

/// What people say about a number and the numbers next to it.
class Rating {
  const new({
    required this.number,
    required this.at,
    required this.good,
    required this.bad,
    required this.all,
    required this.kind,
    required this.near,
  });

  /// A page that looks different than expected counts as one without ratings.
  factory parse(String page, String number, DateTime at) {
    final counts = RegExp(r'(\d+) pozytywn\D*(\d+) neutraln\D*(\d+) negatywn')
        .firstMatch(page);
    final [good, neutral, bad] = [
      for (var i = 1; i <= 3; i++) int.parse(counts?[i] ?? '0'),
    ];
    // Numbers are given out by the hundred, so those next to it tell of it.
    final near = RegExp(
      't-(pos|neu|neg)" href="/numer-telefonu/${number.substring(0, 7)}',
    ).allMatches(page).map((match) => match[1]).toList();
    final badNear = near.where((mark) => mark == 'neg').length;
    return Rating(
      number: number,
      at: at,
      good: good,
      bad: bad,
      all: good + neutral + bad,
      kind: RegExp('najczęściej <b>([^<]*)</b>').firstMatch(page)?[1] ?? '',
      near: near.length >= 3 && badNear * 4 >= near.length * 3,
    );
  }

  factory fromLine(String line) {
    final [number, at, good, bad, all, near, kind] = line.split('|');
    return Rating(
      number: number,
      at: DateTime.parse(at),
      good: int.parse(good),
      bad: int.parse(bad),
      all: int.parse(all),
      near: near == 'near',
      kind: kind,
    );
  }

  final String number;
  final DateTime at;
  final int good;
  final int bad;
  final int all;

  /// What most say it is, in the words of the site.
  final String kind;

  /// Whether the numbers next to it are rated badly.
  final bool near;

  /// As it is kept on the phone.
  String get line => [
    number,
    at.toIso8601String(),
    good,
    bad,
    all,
    if (near) 'near' else '',
    kind.replaceAll('|', ' '),
  ].join('|');

  /// One bad rating alone may be a grudge.
  bool get isBad => bad * 2 > all && (bad > 1 || near);

  bool get nearBad => near && good * 2 <= all;

  bool isFresh(DateTime now) => now.difference(at) < const Duration(days: 7);
}

/// Asks for ratings, once the user agreed, and remembers them.
class RatingStore {
  const new(this._android);

  final Android _android;

  static const _lookup = 'lookup';
  static const _ratings = 'ratings';

  /// Null until the user chose.
  Future<bool?> wanted() async => switch (await _android.getList(_lookup)) {
    ['on'] => true,
    ['off'] => false,
    _ => null,
  };

  /// A no also forgets what was learnt.
  Future<void> want({required bool on}) async {
    await _android.setList(_lookup, [if (on) 'on' else 'off']);
    if (!on) await _save(const {});
  }

  Future<Map<String, Rating>> all() async => {
    for (final line in await _android.getList(_ratings))
      line.split('|').first: Rating.fromLine(line),
  };

  /// What people say about a number: as remembered for a week, else as the
  /// site says now. Null without the user's yes or the internet. The site
  /// learns the number and nothing else about the call.
  Future<Rating?> ask(String number, DateTime now) async {
    if (await wanted() != true) return null;
    final known = (await all())[number];
    if (known != null && known.isFresh(now)) return known;
    try {
      final page = await _android.fetch('$ratingSite$number');
      final rating = Rating.parse(page, number, now);
      await _save({...await all(), number: rating});
      return rating;
    } on PlatformException {
      return null;
    }
  }

  Future<void> keepOnly(Set<String> numbers) async {
    final old = await all();
    final kept = {...old}
      ..removeWhere((number, _) => !numbers.contains(number));
    if (kept.length < old.length) await _save(kept);
  }

  Future<void> _save(Map<String, Rating> ratings) =>
      _android.setList(_ratings, [for (final r in ratings.values) r.line]);
}
