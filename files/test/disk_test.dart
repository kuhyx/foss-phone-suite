import 'dart:io';
import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:kuhy_files/src/disk.dart';
import 'package:kuhy_files/src/entry.dart';
import 'package:kuhy_files/src/file_jobs.dart';

void main() {
  late Directory root;
  String at(String path) => '${root.path}/$path';
  File write(String path, [String text = 'x']) => File(at(path))
    ..createSync(recursive: true)
    ..writeAsStringSync(text);
  List<String> names(Iterable<FileEntry> entries) => entries.map((e) => e.name).toList()..sort();

  setUp(() => root = Directory.systemTemp.createTempSync('files_test'));
  tearDown(() => root.deleteSync(recursive: true));

  test('kinds, MIME types and sorting', () {
    expect(FileKind.of('/a/B.JPG'), FileKind.image);
    expect(FileKind.of('/a/noext'), FileKind.other);
    expect(mimeOf('/a.pdf'), 'application/pdf');
    expect(mimeOf('/a.mp4'), 'video/*');
    FileEntry entry(String name, int size, {bool isFolder = false}) =>
        FileEntry(path: '/$name', isFolder: isFolder, size: size, modified: DateTime(2026, 1, size + 1));
    final entries = [entry('b', 1), entry('A', 2), entry('z', 0, isFolder: true)];
    List<String> sorted(SortBy by, {bool ascending = true}) =>
        sortEntries(entries, by, ascending: ascending).map((e) => e.name).toList();
    expect(sorted(SortBy.name), ['z', 'A', 'b']);
    expect(sorted(SortBy.name, ascending: false), ['z', 'b', 'A']);
    expect(sorted(SortBy.size), ['z', 'b', 'A']);
    expect(sorted(SortBy.date, ascending: false), ['z', 'A', 'b']);
  });

  test('lists, searches, filters and measures', () {
    write('a.jpg', '123');
    write('sub/b.jpg', '4');
    write('sub/.thumbs/c.jpg');
    write('sub/Report.pdf');
    Link(at('dead')).createSync(at('nowhere'));
    expect(names(listFolder(root.path)), ['a.jpg', 'sub']);
    expect(() => listFolder(at('gone')), throwsA(isA<FileSystemException>()));
    expect(names(searchByName([root.path, at('gone')], 'REP')), ['.thumbs', 'Report.pdf']);
    expect(names(searchByName([root.path], 'dead')), hasLength(2)); // The closest, not a link to nothing.
    expect(names(filesOfKind([root.path], FileKind.image)), ['a.jpg', 'b.jpg']);
    expect(names(filesOfKind([root.path], null)), ['Report.pdf', 'a.jpg', 'b.jpg']);
    expect(measure([at('a.jpg'), at('sub')]), (files: 4, bytes: 6));
  });

  test('checks new names', () {
    write('taken');
    expect(nameError(root.path, ''), 'Enter a name');
    expect(nameError(root.path, 'a/b'), contains('cannot contain'));
    expect(nameError(root.path, 'taken'), 'This name is taken');
    expect(nameError(root.path, 'free'), isNull);
    createFolder(root.path, 'made');
    renameEntry(at('made'), 'renamed');
    renameEntry(at('taken'), 'moved');
    expect(names(listFolder(root.path)), ['moved', 'renamed']);
  });

  group('jobs', () {
    late FileJobs jobs;
    setUp(() => jobs = FileJobs());

    test('copy keeps both files, folders and dates', () async {
      final old = DateTime(2020, 5, 4);
      write('src/one.txt', 'one').setLastModifiedSync(old);
      write('src/deep/two.txt', 'two');
      write('dst/src/other.txt');
      expect(await jobs.paste(at('dst')), isNull);
      final progress = <double?>[];
      jobs
        ..pick([at('src')], move: false)
        ..addListener(() => progress.add(jobs.progress));
      expect(await jobs.paste(at('dst')), isNull);
      expect(File(at('dst/src (1)/one.txt')).readAsStringSync(), 'one');
      expect(File(at('dst/src (1)/one.txt')).lastModifiedSync(), old);
      expect(File(at('dst/src (1)/deep/two.txt')).readAsStringSync(), 'two');
      expect(progress, contains(1));
      expect(jobs.clip, isNull);
      expect(jobs.label, isNull);
    });

    test('large files go in pieces and empty ones survive', () async {
      final big = File(at('big'))..writeAsBytesSync(List.filled(33 * 1024 * 1024, 7));
      write('empty', '');
      Directory(at('dst')).createSync();
      jobs.pick([big.path, at('empty')], move: false);
      expect(await jobs.paste(at('dst')), isNull);
      expect(File(at('dst/big')).lengthSync(), big.lengthSync());
      expect(File(at('dst/empty')).lengthSync(), 0);
      expect(planCopy([big.path], at('dst')), hasLength(2));
    });

    test('move renames in place, and never puts a folder into itself', () async {
      write('src/one.txt');
      write('stays.txt');
      Directory(at('dst')).createSync();
      jobs.pick([at('src'), at('stays.txt')], move: true);
      expect(await jobs.paste(at('dst')), isNull);
      expect(names(listFolder(at('dst'))), ['src', 'stays.txt']);
      jobs.pick([at('dst/stays.txt')], move: true);
      expect(await jobs.paste(at('dst')), isNull);
      expect(names(listFolder(at('dst'))), ['src', 'stays.txt']);
      jobs.pick([at('dst')], move: true);
      expect(await jobs.paste(at('dst/src')), 'A folder cannot go inside itself');
      jobs.pick([at('dst')], move: false);
      expect(await jobs.paste(at('dst')), 'A folder cannot go inside itself');
      jobs.dropClip();
      expect(jobs.clip, isNull);
    });

    test('a move to another volume copies, then deletes', () async {
      final other = Directory('/dev/shm').createTempSync('files_test');
      addTearDown(() => other.deleteSync(recursive: true));
      write('one.txt', 'one');
      jobs.pick([at('one.txt')], move: true);
      expect(await jobs.paste(other.path), isNull);
      expect(File('${other.path}/one.txt').readAsStringSync(), 'one');
      expect(File(at('one.txt')).existsSync(), isFalse);
    });

    test('stopping drops the unfinished file', () async {
      File(at('big')).writeAsBytesSync(List.filled(33 * 1024 * 1024, 7));
      Directory(at('dst')).createSync();
      jobs
        ..pick([at('big')], move: false)
        ..addListener(() {
          if (jobs.progress != null) jobs.cancel();
        });
      expect(await jobs.paste(at('dst')), isNull);
      expect(listFolder(at('dst')), isEmpty);
      expect(jobs.clip, isNotNull);
    });

    test('a failed copy says why and cleans up', () async {
      Directory(at('dst')).createSync();
      write('locked');
      Process.runSync('chmod', ['000', at('locked')]);
      jobs.pick([at('locked')], move: false);
      expect(await jobs.paste(at('dst')), 'Permission denied');
      expect(listFolder(at('dst')), isEmpty);
    });

    test('zips and unzips, one job at a time', () async {
      write('src/a.txt', 'a');
      write('b.txt', 'b');
      final zipping = jobs.zip([at('src'), at('b.txt')], root.path);
      expect(await jobs.delete([at('b.txt')]), 'Wait until the current job is done');
      expect(await zipping, isNull);
      expect(await jobs.extract(at('Archive.zip')), isNull);
      expect(File(at('Archive/src/a.txt')).readAsStringSync(), 'a');
      expect(File(at('Archive/b.txt')).readAsStringSync(), 'b');
      expect(await jobs.zip([at('b.txt')], root.path), isNull);
      expect(File(at('b.zip')).existsSync(), isTrue);
      write('bad.zip', 'not a zip');
      expect(await jobs.extract(at('bad.zip')), 'This is not a zip file, or it is empty');
      expect(await jobs.delete([at('b.zip'), at('src'), at('gone')]), isNull);
      expect(names(listFolder(root.path)), ['Archive', 'Archive.zip', 'b.txt', 'bad.zip']);
    });

    test('a damaged zip is reported', () async {
      write('a.txt', 'hello hello hello hello');
      await jobs.zip([at('a.txt')], root.path);
      final bytes = File(at('a.zip')).readAsBytesSync();
      File(at('a.zip')).writeAsBytesSync([
        for (final (i, byte) in bytes.indexed)
          if (i > 34 && i < 50) 255 else byte,
      ]);
      expect(await jobs.extract(at('a.zip')), isNotNull);
      expect(describeError(const FormatException()), 'This file is damaged or not supported');
    });
  });

  test('disk work runs in another isolate', () async {
    write('a');
    final path = root.path;
    expect(await Isolate.run(() => listFolder(path)), hasLength(1));
  });
}
