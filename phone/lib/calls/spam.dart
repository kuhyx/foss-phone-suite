import 'package:flutter/services.dart';
import 'package:suite_phone/app/android.dart';
import 'package:suite_phone/calls/call_log_store.dart';
import 'package:suite_phone/contacts/blocked_store.dart';
import 'package:suite_phone/contacts/fold.dart';

/// Shorter answered calls are no conversation: you heard an advert and hung up.
const _talk = Duration(seconds: 30);

/// Words with which a network names a suspicious caller, as [fold] writes them.
final _warning = RegExp('spam|scam|fraud|oszust|telemarket');

/// Why a number counts as spam.
enum SpamReason {
  marked('You reported this number.'),
  blocked('This number is blocked.'),
  named('Your network warns of this number.'),
  series(
    'It differs only in the last two digits from a number you reported or '
    'blocked.',
  ),
  insistent('It called on several days and you never talked.');

  new(this.words);

  final String words;

  /// The user knows; the rest is a guess.
  String get label => switch (this) {
    marked || blocked => 'Spam',
    _ => 'Suspected spam',
  };
}

/// The digits that tell numbers apart; the country prefix may be missing.
String _key(String number) {
  final digits = digitsOf(number).replaceAll('+', '');
  return digits.length > 9 ? digits.substring(digits.length - 9) : digits;
}

/// The hundred numbers that are given out together. Callers who sell something
/// change between them. Null for a short number.
String? _series(String key) => key.length == 9 ? key.substring(0, 7) : null;

/// What the user said about numbers.
class SpamMarks {
  const new({this.spam = const {}, this.safe = const {}});

  final Set<String> spam;
  final Set<String> safe;
}

class SpamStore {
  const new(this._android);

  final Android _android;

  static const _spam = 'spam';
  static const _safe = 'not_spam';

  Future<SpamMarks> marks() async => SpamMarks(
    spam: (await _android.getList(_spam)).toSet(),
    safe: (await _android.getList(_safe)).toSet(),
  );

  /// Only the default phone app may read the block list.
  Future<Iterable<String>> _blocked() async {
    try {
      if (!await _android.isDefaultDialer()) return const [];
      return (await BlockedStore(_android).all()).values;
    } on PlatformException {
      return const [];
    }
  }

  Future<SpamList> list(
    List<LoggedCall> calls, {
    required bool Function(String number) isContact,
  }) async => SpamList(
    calls,
    marks: await marks(),
    blocked: await _blocked(),
    isContact: isContact,
  );

  Future<void> mark(String number, {required bool spam}) async {
    final key = _key(number);
    final old = await marks();
    Future<void> save(String list, Set<String> keys, {required bool add}) =>
        _android.setList(list, [...keys.where((k) => k != key), if (add) key]);
    await save(_spam, old.spam, add: spam);
    await save(_safe, old.safe, add: !spam);
  }
}

/// Tells spam from the call log alone: no number leaves the phone for it.
class SpamList {
  new(
    Iterable<LoggedCall> calls, {
    required this.isContact,
    this.marks = const SpamMarks(),
    Iterable<String> blocked = const [],
  }) : _blocked = {
         ...blocked.map(_key),
         for (final call in calls)
           if (call.kind == CallKind.blocked) _key(call.number),
       } {
    for (final call in calls) {
      (_calls[_key(call.number)] ??= []).add(call);
    }
    _badSeries = {...marks.spam, ..._blocked}.map(_series).nonNulls.toSet();
  }

  final SpamMarks marks;
  final bool Function(String number) isContact;
  final Set<String> _blocked;
  final _calls = <String, List<LoggedCall>>{};
  late final Set<String> _badSeries;

  SpamReason? reasonFor(String number) {
    final key = _key(number);
    if (key.isEmpty || marks.safe.contains(key)) return null;
    if (marks.spam.contains(key)) return SpamReason.marked;
    if (_blocked.contains(key)) return SpamReason.blocked;
    final calls = _calls[key] ?? const [];
    if (isContact(number) ||
        calls.any((c) => c.kind == CallKind.outgoing || c.length >= _talk)) {
      return null;
    }
    if (calls.any((c) => _warning.hasMatch(fold(c.cachedName)))) {
      return SpamReason.named;
    }
    if (_badSeries.contains(_series(key))) return SpamReason.series;
    final days = {for (final call in calls) dayOf(call.at)};
    return days.length > 1 ? SpamReason.insistent : null;
  }
}
