import 'dart:async';

import 'package:suite_phone/app/android.dart';
import 'package:suite_phone/sms/cells.dart';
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
    final [rows, addresses, unsentSms, unsentMms] = await Future.wait([
      _android.query('$conversationsUri?simple=true', sort: 'date DESC'),
      _android.query(addressesUri),
      _android.query(
        smsUri,
        projection: const ['thread_id', 'type', 'date'],
        selection: 'type IN (4, 5, 6)',
      ),
      _android.query(
        mmsUri,
        projection: const ['thread_id', 'msg_box', 'date'],
        selection: 'msg_box IN (4, 5)',
      ),
    ]);
    // Not Android's own count of errors: chats that Google Messages has sent
    // stay in it.
    final failed = {
      for (final row in unsentSms)
        if (_unsent(intOf(row['type']), dateOf(row)) == MessageState.failed)
          intOf(row['thread_id']),
      for (final row in unsentMms)
        if (_unsent(intOf(row['msg_box']), mmsDateOf(row)) ==
            MessageState.failed)
          intOf(row['thread_id']),
    };
    final numbers = {
      for (final row in addresses) '${row['_id']}': '${row['address']}',
    };
    return await Future.wait([
      for (final row in rows)
        _thread(row, [
          for (final id in '${row['recipient_ids'] ?? ''}'.split(' '))
            ?numbers[id],
        ], failed),
    ]);
  }

  Future<Thread> _thread(
    DbRow row,
    List<String> numbers,
    Set<int> failed,
  ) async {
    final id = intOf(row['_id']);
    final date = dateOf(row);
    final snippet = decoded(row['snippet'], row['snippet_cs']);
    var count = intOf(row['message_count']);
    // Android can count messages that are gone.
    if (snippet.isEmpty && count > 0 && await _isEmpty(id)) count = 0;
    return Thread(
      id: id,
      numbers: numbers,
      date: date,
      snippet: snippet.isEmpty && count > 0
          ? await _mmsSnippet(id, date)
          : snippet,
      unread: intOf(row['read'], 1) == 0,
      failed: failed.contains(id),
      count: count,
    );
  }

  Future<bool> _isEmpty(int threadId) async {
    for (final (uri, real) in const [(mmsUri, _realMms), (smsUri, _realSms)]) {
      final rows = await _android.query(
        uri,
        projection: const ['_id'],
        selection: 'thread_id = ? AND $real',
        args: ['$threadId'],
        sort: 'date DESC LIMIT 1',
      );
      if (rows.isNotEmpty) return false;
    }
    return true;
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
    if (intOf(rows.first['m_type']) == _announced) return 'New MMS';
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
    final date = dateOf(row);
    final state = switch (intOf(row['type'])) {
      1 => MessageState.received,
      final type && (4 || 5 || 6) => _unsent(type, date),
      _ => switch (intOf(row['status'], -1)) {
        0 => MessageState.delivered,
        64 => MessageState.undelivered,
        _ => MessageState.sent,
      },
    };
    final sent = intOf(row['date_sent']);
    return Message(
      copies: [
        Copy(
          '$smsUri/${row['_id']}',
          '${row['address'] ?? ''}',
          state,
          error: state == MessageState.failed ? intOf(row['error_code']) : 0,
        ),
      ],
      threadId: intOf(row['thread_id']),
      date: date,
      text: '${row['body'] ?? ''}',
      unread: state == MessageState.received && intOf(row['read'], 1) == 0,
      simId: simOf(row),
      sentDate: sent == 0 ? null : DateTime.fromMillisecondsSinceEpoch(sent),
    );
  }

  /// For a message in [box], Android's number for where it is. In 5 it has
  /// failed, elsewhere it waits to be sent.
  MessageState _unsent(int box, DateTime date) =>
      box == 5 || now().difference(date) > sendingLimit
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
    final date = mmsDateOf(row);
    final state = switch (intOf(row['msg_box'])) {
      1 => MessageState.received,
      2 => MessageState.sent,
      final box => _unsent(box, date),
    };
    final announced = intOf(row['m_type']) == _announced;
    return Message(
      copies: [
        Copy(
          '$mmsUri/$id',
          withSender && state == MessageState.received ? await _sender(id) : '',
          state,
        ),
      ],
      threadId: intOf(row['thread_id']),
      date: date,
      text: parts?.$1 ?? '',
      subject: decoded(row['sub'], row['sub_cs']),
      attachments: parts?.$2 ?? const [],
      download: !announced
          ? null
          : switch (intOf(row['st'])) {
              129 => DownloadState.running,
              130 => DownloadState.failed,
              135 => DownloadState.gone,
              _ => DownloadState.waiting,
            },
      isMms: true,
      isRcs: '${row['tr_id']}'.startsWith('proto:'),
      unread: state == MessageState.received && intOf(row['read'], 1) == 0,
      simId: simOf(row),
      sentDate: secondsOf(row['date_sent']),
      expires: announced ? secondsOf(row['exp']) : null,
      size: intOf(row['m_size']),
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
      if (type == 'text/plain' && !isTextFile(row)) {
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
}
