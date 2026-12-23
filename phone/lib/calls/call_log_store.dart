import 'package:suite_phone/app/android.dart';
import 'package:suite_phone/contacts/fold.dart';

const callLogAuthority = 'call_log';
const callsUri = 'content://call_log/calls';

enum CallKind { incoming, outgoing, missed, rejected, blocked }

/// One entry of the call log.
class LoggedCall {
  const new({
    required this.id,
    required this.number,
    required this.kind,
    required this.at,
    this.length = Duration.zero,
    this.cachedName = '',
  });

  final int id;

  /// Empty when the caller hid it.
  final String number;
  final CallKind kind;
  final DateTime at;
  final Duration length;
  final String cachedName;
}

/// The calls of one number on one day, newest first.
class CallGroup {
  const new(this.calls);

  final List<LoggedCall> calls;

  LoggedCall get latest => calls.first;
  String get number => latest.number;
}

DateTime dayOf(DateTime time) => DateTime(time.year, time.month, time.day);

/// Groups [calls] (newest first) by number and day.
List<CallGroup> groupCalls(List<LoggedCall> calls) {
  final groups = <CallGroup>[];
  for (final call in calls) {
    final group = groups.reversed
        .takeWhile((g) => dayOf(g.latest.at) == dayOf(call.at))
        .where((g) => sameNumber(g.number, call.number))
        .firstOrNull;
    if (group == null) {
      groups.add(CallGroup([call]));
    } else {
      group.calls.add(call);
    }
  }
  return groups;
}

class CallLogStore {
  const new(this._android);

  final Android _android;

  Future<List<LoggedCall>> all() async {
    final rows = await _android.query(
      callsUri,
      projection: ['_id', 'number', 'type', 'date', 'duration', 'name'],
      sort: 'date DESC',
    );
    int number(Object? value) => int.tryParse('$value') ?? 0;
    return [
      for (final row in rows)
        LoggedCall(
          id: number(row['_id']),
          number: '${row['number'] ?? ''}',
          // CallLog.Calls type numbers; 4 is voicemail, 7 answered elsewhere.
          kind: switch (number(row['type'])) {
            2 => CallKind.outgoing,
            3 => CallKind.missed,
            5 => CallKind.rejected,
            6 => CallKind.blocked,
            _ => CallKind.incoming,
          },
          at: DateTime.fromMillisecondsSinceEpoch(number(row['date'])),
          length: Duration(seconds: number(row['duration'])),
          cachedName: '${row['name'] ?? ''}',
        ),
    ];
  }

  Future<void> delete(Iterable<LoggedCall> calls) => _android.batch(
    callLogAuthority,
    [for (final call in calls) Op.delete('$callsUri/${call.id}')],
  );

  Future<void> deleteAll() =>
      _android.batch(callLogAuthority, const [Op.delete(callsUri)]);
}
