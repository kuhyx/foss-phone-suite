import 'package:suite_phone/app/android.dart';

import '../../support/fake_android.dart';

/// A small stand-in for Android's message database.
class FakeMessages {
  new(this.android) {
    android.filter = _query;
  }

  final FakeAndroid android;
  final List<DbRow> threads = [];
  final List<DbRow> addresses = [];
  final List<DbRow> sms = [];
  final List<DbRow> mms = [];
  final List<DbRow> parts = [];
  final senders = <int, String>{};
  var _id = 0;

  /// Every query as `uri selection args`.
  final queries = <String>[];

  /// [count] and [errors] are what Android counted, which can be wrong.
  void addThread(
    int id,
    List<String> numbers, {
    DateTime? date,
    String snippet = '',
    bool unread = false,
    int count = 1,
    int errors = 0,
  }) {
    final ids = <int>[];
    for (final number in numbers) {
      ids.add(addresses.length + 1);
      addresses.add({'_id': ids.last, 'address': number});
    }
    threads.add({
      '_id': id,
      'date': (date ?? DateTime(2026, 12, 23, 10)).millisecondsSinceEpoch,
      'message_count': count,
      'recipient_ids': ids.join(' '),
      'snippet': snippet.isEmpty ? null : snippet,
      'snippet_cs': 0,
      'read': unread ? 0 : 1,
      'error': errors,
    });
  }

  /// [type]: 1 received, 2 sent, 4 sending, 5 failed.
  int addSms(
    int thread,
    String body, {
    String from = '+48600100200',
    int type = 1,
    DateTime? date,
    int status = -1,
    int error = 0,
    bool unread = false,
    int? sim,
    DateTime? sentDate,
  }) {
    sms.add({
      '_id': ++_id,
      'thread_id': thread,
      'address': from,
      'body': body,
      'date': (date ?? DateTime(2026, 12, 23, 10)).millisecondsSinceEpoch,
      'date_sent': sentDate?.millisecondsSinceEpoch ?? 0,
      'type': type,
      'status': status,
      'error_code': error,
      'read': unread ? 0 : 1,
      'sub_id': sim ?? -1,
    });
    return _id;
  }

  /// [parts] are `(type, text or file name)`.
  int addMms(
    int thread,
    List<(String, String)> parts, {
    int box = 1,
    int messageType = 132,
    int st = 0,
    DateTime? date,
    DateTime? expires,
    int size = 0,
    String? sender,
    String? subject,
    bool unread = false,
    String? transaction,
  }) {
    final id = ++_id;
    mms.add({
      '_id': id,
      'thread_id': thread,
      'date':
          (date ?? DateTime(2026, 12, 23, 10)).millisecondsSinceEpoch ~/ 1000,
      'date_sent': 0,
      'msg_box': box,
      'm_type': messageType,
      'sub': subject,
      'sub_cs': 106,
      'read': unread ? 0 : 1,
      'st': st,
      'exp': (expires?.millisecondsSinceEpoch ?? 0) ~/ 1000,
      'm_size': size,
      'sub_id': 1,
      'tr_id': transaction,
    });
    if (sender != null) senders[id] = sender;
    for (final (type, value) in parts) {
      final isText = type == 'text/plain';
      this.parts.add({
        '_id': ++_id,
        'mid': id,
        'ct': type,
        'text': isText ? value : null,
        'name': isText ? null : value,
        'cl': null,
        'fn': null,
      });
    }
    return id;
  }

  List<DbRow>? _query(String uri, String? selection, List<String> args) {
    queries.add('$uri $selection $args');
    final where = selection ?? '';
    if (uri == 'content://mms-sms/conversations?simple=true') {
      return _newest(threads);
    }
    if (uri == 'content://mms-sms/canonical-addresses') return addresses;
    if (uri == 'content://sms') return _newest(_match(sms, where, args));
    if (uri == 'content://mms') return _newest(_match(mms, where, args));
    if (uri == 'content://mms/part') return _match(parts, where, args);
    if (RegExp(r'^content://mms/(\d+)/addr$').firstMatch(uri) case final m?) {
      final sender = senders[int.parse(m[1]!)];
      return [
        if (sender != null) {'address': sender, 'type': 137},
      ];
    }
    return null;
  }

  static List<DbRow> _newest(List<DbRow> rows) => [...rows]
    ..sort((a, b) {
      final byDate = (b['date']! as int).compareTo(a['date']! as int);
      return byDate != 0 ? byDate : (b['_id']! as int) - (a['_id']! as int);
    });

  static List<DbRow> _match(List<DbRow> rows, String where, List<String> args) {
    final ids = RegExp(r'(\w+) IN \(([\d, ]+)\)').firstMatch(where);
    return [
      for (final row in rows)
        if ((!where.contains('thread_id = ?') ||
                '${row['thread_id']}' == args.first) &&
            (!where.contains('date >= ?') ||
                (row['date']! as int) >= int.parse(args[1])) &&
            (!(ids != null && ids[1] != 'm_type') ||
                ids[2]!.split(', ').contains('${row[ids[1]]}')) &&
            (!where.contains('LIKE') || _like(row, args)))
          row,
    ];
  }

  /// As SQLite: upper and lower case are the same only for a-z.
  static bool _like(DbRow row, List<String> args) {
    String fold(String text) => text.replaceAllMapped(
      RegExp('[A-Z]'),
      (match) => match[0]!.toLowerCase(),
    );
    final text = fold('${row['body'] ?? row['text'] ?? ''}');
    return args.any((arg) {
      final inner = arg.substring(1, arg.length - 1);
      return text.contains(
        fold(inner.replaceAllMapped(RegExp(r'\\(.)'), (match) => match[1]!)),
      );
    });
  }
}
