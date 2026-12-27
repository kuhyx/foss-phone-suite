import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kuhy_files/main.dart' as app;
import 'package:kuhy_files/src/disk.dart';
import 'package:kuhy_files/src/entry_tile.dart';
import 'package:kuhy_files/src/file_jobs.dart';
import 'package:kuhy_files/src/hidden_disk.dart';
import 'package:kuhy_files/src/storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suite_kit/suite_kit.dart';

const _kotlin = 'android/app/src/main/kotlin/com/kuhy/files/HiddenFiles.kt';

/// A 1x1 GIF.
const _gif = [
  ...[
    0x47,
    0x49,
    0x46,
    0x38,
    0x39,
    0x61,
    1,
    0,
    1,
    0,
    0x80,
    0,
    0,
    0,
    0,
    0,
    255,
    255,
    255,
    0x2c,
    0,
    0,
    0,
    0,
    1,
    0,
  ],
  ...[1, 0, 0, 2, 2, 0x44, 1, 0, 0x3b],
];

/// What lies below [root]: names, contents and times.
Map<String, String> _contents(Directory root) => {
  for (final item in root.listSync(recursive: true))
    item.path: item is File ? '${item.readAsBytesSync()} ${item.lastModifiedSync()}' : 'folder',
};

void main() {
  late Directory root;
  late Map<String, String> before;
  String hidden(String path) => '/hidden${root.path}/$path';

  setUp(() {
    root = Directory.systemTemp.createTempSync('hidden_files_test');
    File('${root.path}/note.txt').writeAsStringSync('hello');
    File('${root.path}/photo.gif').writeAsBytesSync(_gif);
    Directory('${root.path}/folder').createSync();
    File('${root.path}/folder/inner.txt').writeAsStringSync('inside');
    Link('${root.path}/link').createSync('${root.path}/note.txt');
    zipInto(['${root.path}/note.txt'], root.path);
    before = _contents(root);
  });
  tearDown(() {
    IOOverrides.global = null;
    expect(_contents(root), before, reason: 'the hidden screen changed a file');
    root.deleteSync(recursive: true);
  });

  test('Kotlin answers only what reads, with paths that lead nowhere', () {
    final source = File(_kotlin).readAsStringSync();
    expect(RegExp(r'"(\w+)" ->').allMatches(source).map((name) => name[1]), ['volumes']);
    expect(source, contains('else -> throw Refused()'));
    expect(source, contains(r'"path" to "/hidden${it["path"]}"'));
    expect(() => listFolder(hidden('')), throwsA(isA<FileSystemException>()));
  });

  test('files can be listed, searched, measured and read', () async {
    final entries = await HiddenDisk.run(() => listFolder(hidden('.')));
    expect(
      {for (final entry in entries) entry.name},
      {'note.txt', 'photo.gif', 'folder', 'link', 'note.zip'},
    );
    expect(entries.every((entry) => entry.path.startsWith('/hidden/')), isTrue);
    final found = await HiddenDisk.run(() => searchByName([hidden('.')], 'inner'));
    expect(found.first.name, 'inner.txt');
    expect((await HiddenDisk.run(() => measure([hidden('folder')]))).bytes, 6);
    final text = await HiddenDisk.run(() => File(hidden('note.txt')).openSync().readSync(9));
    expect(String.fromCharCodes(text), 'hello');
  });

  test('no job changes a file, on a path of the phone neither', () async {
    final jobs = FileJobs(run: HiddenDisk.run);
    const refused = 'The hidden screen only looks.';
    for (final folder in ['/hidden${root.path}', root.path]) {
      final note = '$folder/note.txt';
      for (final move in [false, true]) {
        jobs.pick([note], move: move);
        // Every job drops its own leftovers in this isolate, so it is guarded as in main().
        IOOverrides.global = HiddenDisk();
        expect(await jobs.paste('$folder/folder'), refused);
        IOOverrides.global = null;
      }
      expect(await jobs.delete([note, '$folder/folder']), refused);
      expect(await jobs.zip([note], folder), refused);
      expect(await jobs.extract('$folder/note.zip'), refused);
      for (final work in [
        () => renameEntry(note, 'other.txt'),
        () => renameEntry('$folder/folder', 'other'),
        () => createFolder(folder, 'new'),
        () => Link('$folder/link').deleteSync(),
      ]) {
        await expectLater(HiddenDisk.run(work), throwsA(isA<FileSystemException>()));
      }
    }
  });

  testWidgets('started for the hidden screen, the app shows the files', (tester) async {
    SharedPreferences.setMockInitialValues({'grid': true});
    TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger
      ..setMockMethodCallHandler(SuiteSystem.channel, (_) async => true)
      ..setMockMethodCallHandler(
        Storage.channel,
        (_) async => [
          {'path': '/hidden${root.path}', 'label': 'Phone', 'total': 2048, 'free': 1024},
        ],
      );
    await tester.runAsync(() async {
      await app.main(['hidden']);
      Future<void> until(Finder finder) async {
        for (var i = 0; i < 200 && finder.evaluate().isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
          await tester.pump(const Duration(milliseconds: 20));
        }
      }

      await until(find.text('Phone'));
      await tester.tap(find.text('Phone'));
      await until(find.text('photo.gif'));
      expect(find.byType(EntryTile), findsNWidgets(5));
      // The picture is read through the same guard.
      await until(find.byWidgetPredicate((widget) => widget is RawImage && widget.image != null));
      expect(find.byWidgetPredicate((widget) => widget is RawImage && widget.image != null), findsOneWidget);
    });
  });
}
