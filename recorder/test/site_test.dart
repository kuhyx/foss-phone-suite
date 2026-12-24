import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kuhy_recorder/src/recording.dart';
import 'package:kuhy_recorder/src/site/site_folder.dart';

void main() {
  const first = '/Recordings/Recorder/2026-12-24 09.05.03.m4a';
  late SiteFolder<String> folder;
  late List<Map<String, String?>> kept;

  SiteSound<String> sound(String sound) => SiteSound(
    sound: sound,
    size: 7,
    duration: const Duration(seconds: 2),
    modified: DateTime(2026, 12, 24, 9, 5, 3),
  );

  setUp(() async {
    kept = [];
    folder = SiteFolder((changes) async {
      kept.add({for (final MapEntry(:key, :value) in changes.entries) key: value?.sound});
    });
    await folder.add(sound('hello'));
    IOOverrides.global = folder;
    addTearDown(() => IOOverrides.global = null);
  });

  test('a recording is called after its time and listed the way the phone does it', () {
    expect(kept, [
      {first: 'hello'},
    ]);
    final recording = Recording.of(folder.list().single);
    expect(recording.path, first);
    expect(recording.name, '2026-12-24 09.05.03');
    expect(recording.duration, const Duration(seconds: 2));
    expect(recording.size, 7);
    expect(recording.modified, DateTime(2026, 12, 24, 9, 5, 3));
  });

  test('a recording the browser has no room for is not listed', () async {
    folder = SiteFolder((_) async => throw const FileSystemException('full'));
    await expectLater(folder.add(sound('hello')), throwsA(isA<FileSystemException>()));
    expect(folder.list(), isEmpty);
  });

  test('renaming moves the sound to its new name in one go', () {
    const second = '/Recordings/Recorder/Talk.m4a';
    expect(File(second).existsSync(), isFalse);
    expect(File(first).renameSync(second).path, second);
    expect(File(first).existsSync(), isFalse);
    expect(File(second).existsSync(), isTrue);
    expect(kept.last, {second: 'hello', first: null});
  });

  test('deleting takes the sound away', () {
    File(first).deleteSync();
    expect(folder.list(), isEmpty);
    expect(kept.last, {first: null});
  });

  test('a recording another tab deleted gives the same error as a missing file', () {
    folder.sounds = {};
    expect(File(first).deleteSync, throwsA(isA<FileSystemException>()));
    expect(
      () => File(first).renameSync('/Recordings/Recorder/Talk.m4a'),
      throwsA(isA<FileSystemException>()),
    );
  });

  test('anything else a file can do is not there', () {
    expect(File(first).readAsStringSync, throwsNoSuchMethodError);
  });
}
