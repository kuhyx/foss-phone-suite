import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:kuhy_diagnostics/src/check.dart';
import 'package:kuhy_diagnostics/src/device.dart';

/// So many runs stay on the phone until a computer fetches them.
const keptRecords = 100;

/// One check of a run, with the raw answers its verdict rests on.
typedef Finding = ({Check check, Result result, Map<String, List<Object?>> measured});

/// Leaves what a run found in a folder that the owner's computer reads with adb
/// (pc/results.py). The app itself has no network permission.
void writeRecord(PhoneInfo phone, DateTime now, List<Finding> findings) {
  final path = phone.records;
  if (path == null || findings.isEmpty) return;
  final at = now.toUtc().toIso8601String();
  final text = jsonEncode({
    'at': at,
    'app': phone.app,
    'phone': phone.name,
    'android': phone.android,
    'patch': phone.patch,
    'checks': [
      for (final (:check, :result, :measured) in findings)
        {
          'check': check.name,
          'title': check.title,
          'outcome': result.outcome.name,
          'why': result.note,
          if (measured.isNotEmpty) 'measured': measured,
        },
    ],
    // JSON has no word for the NaN of a broken sensor.
  }, toEncodable: (value) => '$value');
  try {
    final folder = Directory(path)..createSync(recursive: true);
    // Under its own name only once it is whole: the computer may look at any moment.
    File('$path/new').writeAsStringSync(text, flush: true);
    File('$path/new').renameSync('$path/${at.replaceAll(':', '-')}.json');
    final old = [
      for (final file in folder.listSync())
        if (file.path.endsWith('.json')) file.path,
    ]..sort();
    for (final file in old.take(old.length - keptRecords < 0 ? 0 : old.length - keptRecords)) {
      File(file).deleteSync();
    }
  } on FileSystemException catch (e) {
    // The results on the screen matter more than their copy.
    debugPrint('No record of this run: $e');
  }
}
