import 'package:flutter_test/flutter_test.dart';
import 'package:suite_phone/calls/call_log_store.dart';

import '../support/fake_android.dart';

void main() {
  int at(int day, int hour) =>
      DateTime(2026, 12, day, hour).millisecondsSinceEpoch;

  test('reads the log and groups it by number and day', () async {
    final android = FakeAndroid()
      ..tables[callsUri] = [
        for (final (id, number, type, date) in [
          (1, '600100200', 3, at(23, 12)),
          (2, '700', 2, at(23, 11)),
          (3, '+48 600 100 200', 1, at(23, 10)),
          (4, '600100200', 5, at(22, 10)),
          (5, null, 6, at(22, 9)),
          (6, '', 4, at(22, 8)),
        ])
          {'_id': id, 'number': number, 'type': type, 'date': date},
      ];
    final store = CallLogStore(android);
    final calls = await store.all();
    expect(calls.map((c) => c.kind), [
      CallKind.missed,
      CallKind.outgoing,
      CallKind.incoming,
      CallKind.rejected,
      CallKind.blocked,
      CallKind.incoming,
    ]);
    final groups = groupCalls(calls);
    expect(groups.map((g) => g.calls.map((c) => c.id).join(',')), [
      '1,3',
      '2',
      '4',
      '5,6',
    ]);

    await store.delete(groups.first.calls);
    await store.deleteAll();
    expect(android.ops.map((op) => op.uri), [
      '$callsUri/1',
      '$callsUri/3',
      callsUri,
    ]);
  });
}
