import 'dart:async';
import 'dart:convert';

import 'package:suite_phone/app/android.dart';
import 'package:suite_phone/sms/message.dart';

const smsUri = 'content://sms';
const mmsUri = 'content://mms';
const partUri = 'content://mms/part';
const conversationsUri = 'content://mms-sms/conversations';
const addressesUri = 'content://mms-sms/canonical-addresses';

/// Longer than Android ever takes; the app was killed while sending.
const sendingLimit = Duration(minutes: 15);

const _smsColumns = [
  '_id', 'thread_id', 'address', 'body', 'date', 'date_sent', 'type', //
  'status', 'error_code', 'read', 'sub_id',
];
const _mmsColumns = [
  '_id', 'thread_id', 'date', 'date_sent', 'msg_box', 'm_type', 'sub', //
  'sub_cs', 'read', 'st', 'exp', 'm_size', 'sub_id', 'tr_id',
];

// Drafts of other apps are hidden: they are not messages yet.
const _realSms = 'type != 3';
const _realMms = 'msg_box != 3 AND m_type IN (128, 130, 132)';
const _announced = 130;

/// Android's message database, which every messages app shares.
class MessageStore {
  new(this._android, {this.now = DateTime.now});

  final Android _android;
  final DateTime Function() now;

  /// Texts and senders of MMS take a query each and never change.
  final _snippets = <(int, DateTime), String>{};
  final _senders = <String, String>{};

  // Two queries at once go through Future.wait: `.wait` on a record would hide
  // Android's PlatformException, which the pages catch, in an error of its own.

  /// All conversations, newest first.
  Future<List<Thread>> threads() async {
    final [rows, addresses] = await Future.wait([
      _android.query('$conversationsUri?simple=true', sort: 'date DESC'),
      _android.query(addressesUri),
    ]);
    final numbers = {
      for (final row in addresses) '${row['_id']}': '${row['address']}',
    };
    return await Future.wait([
      for (final row in rows)
        _thread(row, [
          for (final id in '${row['recipient_ids'] ?? ''}'.split(' '))
            ?numbers[id],
        ]),
    ]);
  }

  Future<Thread> _thread(DbRow row, List<String> numbers) async {
    final id = _int(row['_id']);
    final date = DateTime.fromMillisecondsSinceEpoch(_int(row['date']));
    final count = _int(row['message_count']);
    final snippet = _decoded(row['snippet'], row['snippet_cs']);
    return Thread(
      id: id,
      numbers: numbers,
      date: date,
      snippet: snippet.isEmpty && count > 0
          ? await _mmsSnippet(id, date)
          : snippet,
      unread: _int(row['read'], 1) == 0,
      failed: _int(row['error']) > 0,
      count: count,
    );
  }

  /// Android leaves the snippet empty for an MMS without a subject.
  Future<String> _mmsSnippet(int threadId, DateTime date) async {
    final known = _snippets[(threadId, date)];
    if (known != null) return known;
    final rows = await _android.query(
      mmsUri,
      projection: const ['_id', 'm_type'],
      selection: 'thread_id = ? AND $_realMms',
      args: ['$threadId'],
      sort: 'date DESC LIMIT 1',
    );
    if (rows.isEmpty) return '';
    if (_int(rows.first['m_type']) == _announced) return 'New MMS';
    final parts = await _parts(['${rows.first['_id']}']);
    final (text, attachments) =
        parts.values.firstOrNull ?? ('', const <Attachment>[]);
    return _snippets[(threadId, date)] = text.isNotEmpty
        ? text
        : switch (attachments) {
            [] => 'MMS',
            [final one] => one.isPicture ? 'Picture' : one.name,
            _ => '${attachments.length} files',
          };
  }

  /// The newest [limit] messages of a conversation, newest first.
  Future<List<Message>> messages(
    int threadId, {
    required int limit,
    bool isGroup = false,
  }) => _load('thread_id = ?', ['$threadId'], limit, withSenders: isGroup);

  /// How many messages are at least as new as [date].
  Future<int> countSince(int threadId, DateTime date) async {
    final ms = date.millisecondsSinceEpoch;
    final [sms, mms] = await Future.wait([
      _android.query(
        smsUri,
        projection: const ['_id'],
        selection: 'thread_id = ? AND date >= ?',
        args: ['$threadId', '$ms'],
      ),
      _android.query(
        mmsUri,
        projection: const ['_id'],
        selection: 'thread_id = ? AND date >= ?',
        args: ['$threadId', '${ms ~/ 1000}'],
      ),
    ]);
    return sms.length + mms.length;
  }

  /// Messages holding [text], newest first.
  Future<List<Message>> search(String text, {int limit = 100}) async {
    final wanted = _casings(text.trim());
    String like(String column) =>
        '(${wanted.map((_) => "$column LIKE ? ESCAPE '\\'").join(' OR ')})';
    final parts = await _android.query(
      partUri,
      projection: const ['mid'],
      selection: "ct = 'text/plain' AND ${like('text')}",
      args: wanted,
      sort: '_id DESC LIMIT $limit',
    );
    final ids = {for (final part in parts) '${part['mid']}'};
    final [sms, mms] = await Future.wait([
      _sms(like('body'), wanted, limit),
      if (ids.isEmpty)
        Future.syncValue(const <Message>[])
      else
        _mms('_id IN (${ids.join(', ')})', const [], limit),
    ]);
    return _newest([...sms, ...mms], limit);
  }

  /// SQLite ignores case only for plain Latin letters, so "ł" needs help.
  static List<String> _casings(String text) {
    final lower = text.toLowerCase();
    return {
      text,
      lower,
      text.toUpperCase(),
      if (lower.isNotEmpty) lower[0].toUpperCase() + lower.substring(1),
    }.map((form) {
      final plain = form.replaceAllMapped(
        RegExp(r'[\\%_]'),
        (match) => '\\${match[0]}',
      );
      return '%$plain%';
    }).toList();
  }

  Future<List<Message>> _load(
    String selection,
    List<String> args,
    int limit, {
    required bool withSenders,
  }) async {
    final [sms, mms] = await Future.wait([
      _sms(selection, args, limit),
      _mms(selection, args, limit, withSenders: withSenders),
    ]);
    return _newest([...sms, ...mms], limit);
  }

  static List<Message> _newest(List<Message> messages, int limit) {
    // Stable, so that messages of one moment keep the database's order.
    final order = {for (final (i, m) in messages.indexed) m.id: i};
    messages.sort((a, b) {
      final byDate = b.date.compareTo(a.date);
      return byDate != 0 ? byDate : order[a.id]!.compareTo(order[b.id]!);
    });
    return messages.take(limit).toList();
  }

  Future<List<Message>> _sms(
    String selection,
    List<String> args,
    int limit,
  ) async {
    final rows = await _android.query(
      smsUri,
      projection: _smsColumns,
      selection: '$selection AND $_realSms',
      args: args,
      sort: 'date DESC, _id DESC LIMIT $limit',
    );
    final messages = <Message>[];
    for (final row in rows) {
      final message = _fromSms(row);
      final last = messages.lastOrNull;
      // One text to a group is a row for each person, all of one date.
      if (last != null &&
          message.mine &&
          last.mine &&
          last.threadId == message.threadId &&
          last.date == message.date &&
          last.text == message.text) {
        messages.last = last.mergedWith(message);
      } else {
        messages.add(message);
      }
    }
    return messages;
  }

  Message _fromSms(DbRow row) {
    final date = DateTime.fromMillisecondsSinceEpoch(_int(row['date']));
    final state = switch (_int(row['type'])) {
      1 => MessageState.received,
      5 => MessageState.failed,
      4 || 6 => _pending(date),
      _ => switch (_int(row['status'], -1)) {
        0 => MessageState.delivered,
        64 => MessageState.undelivered,
        _ => MessageState.sent,
      },
    };
    final sent = _int(row['date_sent']);
    return Message(
      copies: [
        Copy(
          '$smsUri/${row['_id']}',
          '${row['address'] ?? ''}',
          state,
          error: state == MessageState.failed ? _int(row['error_code']) : 0,
        ),
      ],
      threadId: _int(row['thread_id']),
      date: date,
      text: '${row['body'] ?? ''}',
      unread: state == MessageState.received && _int(row['read'], 1) == 0,
      simId: _sim(row),
      sentDate: sent == 0 ? null : DateTime.fromMillisecondsSinceEpoch(sent),
    );
  }

  MessageState _pending(DateTime date) => now().difference(date) > sendingLimit
      ? MessageState.failed
      : MessageState.sending;

  Future<List<Message>> _mms(
    String selection,
    List<String> args,
    int limit, {
    bool withSenders = false,
  }) async {
    final rows = await _android.query(
      mmsUri,
      projection: _mmsColumns,
      selection: '$selection AND $_realMms',
      args: args,
      sort: 'date DESC, _id DESC LIMIT $limit',
    );
    if (rows.isEmpty) return const [];
    final parts = await _parts([for (final row in rows) '${row['_id']}']);
    return await Future.wait([
      for (final row in rows)
        _fromMms(row, parts['${row['_id']}'], withSender: withSenders),
    ]);
  }

  Future<Message> _fromMms(
    DbRow row,
    (String, List<Attachment>)? parts, {
    required bool withSender,
  }) async {
    final id = '${row['_id']}';
    final date = _seconds(row['date']) ?? DateTime(1970);
    final state = switch (_int(row['msg_box'])) {
      1 => MessageState.received,
      2 => MessageState.sent,
      5 => MessageState.failed,
      _ => _pending(date),
    };
    final announced = _int(row['m_type']) == _announced;
    return Message(
      copies: [
        Copy(
          '$mmsUri/$id',
          withSender && state == MessageState.received ? await _sender(id) : '',
          state,
        ),
      ],
      threadId: _int(row['thread_id']),
      date: date,
      text: parts?.$1 ?? '',
      subject: _decoded(row['sub'], row['sub_cs']),
      attachments: parts?.$2 ?? const [],
      download: !announced
          ? null
          : switch (_int(row['st'])) {
              129 => DownloadState.running,
              130 => DownloadState.failed,
              135 => DownloadState.gone,
              _ => DownloadState.waiting,
            },
      isMms: true,
      isRcs: '${row['tr_id']}'.startsWith('proto:'),
      unread: state == MessageState.received && _int(row['read'], 1) == 0,
      simId: _sim(row),
      sentDate: _seconds(row['date_sent']),
      expires: announced ? _seconds(row['exp']) : null,
      size: _int(row['m_size']),
    );
  }

  Future<String> _sender(String mmsId) async =>
      _senders[mmsId] ??= await () async {
        final rows = await _android.query(
          '$mmsUri/$mmsId/addr',
          projection: const ['address', 'type'],
          selection: 'type = 137',
        );
        return '${rows.firstOrNull?['address'] ?? ''}';
      }();

  /// Whether a text part is a file somebody attached and not what they wrote.
  /// This app calls attached files `file0.txt`, `file1.txt`... on their way
  /// (MmsSender.kt); others can say it with a disposition and a file name.
  /// When in doubt it is text: words must never hide in a file. Unread.kt
  /// follows the same rule.
  static bool _isTextFile(Map<String, Object?> row) =>
      RegExp(r'^file\d+(\.|$)').hasMatch('${row['cl'] ?? ''}') ||
      '${row['cd']}'.toLowerCase() == 'attachment' &&
          '${row['fn'] ?? ''}'.isNotEmpty;

  /// Text and files of each of these MMS.
  Future<Map<String, (String, List<Attachment>)>> _parts(
    List<String> ids,
  ) async {
    final rows = await _android.query(
      partUri,
      projection: const ['_id', 'mid', 'ct', 'text', 'name', 'cl', 'cd', 'fn'],
      selection: 'mid IN (${ids.join(', ')})',
      sort: 'mid, seq, _id',
    );
    final found = <String, (String, List<Attachment>)>{};
    for (final row in rows) {
      final type = '${row['ct']}';
      if (type == 'application/smil') continue; // Only the layout.
      final key = '${row['mid']}';
      final (text, files) = found[key] ?? ('', const <Attachment>[]);
      if (type == 'text/plain' && !_isTextFile(row)) {
        final more = '${row['text'] ?? ''}';
        found[key] = (text.isEmpty ? more : '$text\n$more', files);
        continue;
      }
      final name = [
        row['name'],
        row['fn'],
        row['cl'],
      ].whereType<String>().where((name) => name.isNotEmpty).firstOrNull;
      found[key] = (
        text,
        [
          ...files,
          Attachment(
            uri: '$partUri/${row['_id']}',
            type: type,
            name: name ?? 'File',
          ),
        ],
      );
    }
    return found;
  }

  Future<void> markRead(int threadId) => _android.batch('mms-sms', [
    Op.update('$conversationsUri/$threadId', const {
      'read': 1,
      'seen': 1,
    }, selection: 'read = 0 OR seen = 0'),
  ]);

  /// Marks the last received message, which makes the conversation unread.
  Future<bool> markUnread(int threadId) async {
    final messages = await _load(
      'thread_id = ?',
      ['$threadId'],
      50,
      withSenders: false,
    );
    final last = messages.where((message) => !message.mine).firstOrNull;
    if (last == null) return false;
    await _android.batch(last.isMms ? 'mms' : 'sms', [
      Op.update(last.id, const {'read': 0}),
    ]);
    return true;
  }

  Future<void> deleteThreads(Iterable<int> ids) => _android.batch('mms-sms', [
    for (final id in ids) Op.delete('$conversationsUri/$id'),
  ]);

  Future<void> deleteMessages(Iterable<Message> messages) async {
    for (final (authority, isMms) in [('sms', false), ('mms', true)]) {
      final ops = [
        for (final message in messages)
          if (message.isMms == isMms)
            for (final copy in message.copies) Op.delete(copy.uri),
      ];
      if (ops.isNotEmpty) await _android.batch(authority, ops);
    }
  }

  static int _int(Object? value, [int missing = 0]) =>
      value is int ? value : int.tryParse('$value') ?? missing;

  /// MMS dates count seconds.
  static DateTime? _seconds(Object? value) => _int(value) == 0
      ? null
      : DateTime.fromMillisecondsSinceEpoch(_int(value) * 1000);

  static int? _sim(DbRow row) {
    final id = _int(row['sub_id'], -1);
    return id < 0 ? null : id;
  }

  /// Subjects are stored byte by byte with the number of their charset;
  /// 106 is UTF-8.
  static String _decoded(Object? value, Object? charset) {
    final text = '${value ?? ''}';
    if (_int(charset) != 106 || text.codeUnits.any((unit) => unit > 0xff)) {
      return text;
    }
    return utf8.decode(latin1.encode(text), allowMalformed: true);
  }
}
