import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kuhy_diagnostics/src/automatic.dart';
import 'package:kuhy_diagnostics/src/check.dart';

/// A worn-out memory chip: takes everything, remembers nothing.
class _Forgetful extends Fake implements File {
  @override
  void writeAsBytesSync(List<int> bytes, {FileMode mode = FileMode.write, bool flush = false}) {}

  @override
  Uint8List readAsBytesSync() => Uint8List(4);

  @override
  bool existsSync() => false;
}

void main() {
  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync('diagnostics_test'));
  tearDown(() => folder.deleteSync(recursive: true));

  test('the memory gives back what it was given, and nothing stays behind', () {
    final result = testStorage(folder.path);
    expect(result.outcome, Outcome.passed);
    expect(result.note, matches(r'^Reads back what it wrote, \d+ MB/s$'));
    expect(folder.listSync(), isEmpty);
  });

  test('a memory that forgets fails', () {
    final result = IOOverrides.runZoned(() => testStorage(folder.path), createFile: (_) => _Forgetful());
    expect(result.outcome, Outcome.failed);
    expect(result.note, 'Reads back something else than it wrote');
  });

  test('a memory that refuses fails with the reason', () {
    final result = testStorage('${folder.path}/missing');
    expect(result.outcome, Outcome.failed);
    expect(result.note, 'No such file or directory');
  });
}
