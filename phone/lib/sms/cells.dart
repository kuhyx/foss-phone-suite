import 'dart:convert';

import 'package:suite_phone/app/android.dart';

// What stands in the cells of Android's message database.

int intOf(Object? value, [int missing = 0]) =>
    value is int ? value : int.tryParse('$value') ?? missing;

/// MMS dates count seconds.
DateTime? secondsOf(Object? value) => intOf(value) == 0
    ? null
    : DateTime.fromMillisecondsSinceEpoch(intOf(value) * 1000);

/// When a conversation or an SMS is from.
DateTime dateOf(DbRow row) =>
    DateTime.fromMillisecondsSinceEpoch(intOf(row['date']));

DateTime mmsDateOf(DbRow row) => secondsOf(row['date']) ?? DateTime(1970);

int? simOf(DbRow row) {
  final id = intOf(row['sub_id'], -1);
  return id < 0 ? null : id;
}

/// Subjects are stored byte by byte with the number of their charset;
/// 106 is UTF-8.
String decoded(Object? value, Object? charset) {
  final text = '${value ?? ''}';
  if (intOf(charset) != 106 || text.codeUnits.any((unit) => unit > 0xff)) {
    return text;
  }
  return utf8.decode(latin1.encode(text), allowMalformed: true);
}

/// Whether a text part is a file somebody attached and not what they wrote.
/// This app calls attached files `file0.txt`, `file1.txt`... on their way
/// (MmsSender.kt); others can say it with a disposition and a file name.
/// When in doubt it is text: words must never hide in a file. Unread.kt
/// follows the same rule.
bool isTextFile(DbRow row) =>
    RegExp(r'^file\d+(\.|$)').hasMatch('${row['cl'] ?? ''}') ||
    '${row['cd']}'.toLowerCase() == 'attachment' &&
        '${row['fn'] ?? ''}'.isNotEmpty;
