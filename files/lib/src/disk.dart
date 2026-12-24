import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:fuzzy_search/fuzzy_search.dart';
import 'package:kuhy_files/src/entry.dart';
import 'package:path/path.dart' as p;

/// Reads and changes the disk synchronously, so each call can run whole in a background isolate.

FileEntry? _read(String path) {
  final stat = FileStat.statSync(path);
  if (stat.type == FileSystemEntityType.notFound) return null;
  final isFolder = stat.type == FileSystemEntityType.directory;
  return FileEntry(path: path, isFolder: isFolder, size: isFolder ? 0 : stat.size, modified: stat.modified);
}

/// What [folder] holds. Throws when it cannot be read.
List<FileEntry> listFolder(String folder) => [
  for (final item in Directory(folder).listSync(followLinks: false)) ?_read(item.path),
];

/// The path of every file and folder below [roots], skipping what cannot be read.
Iterable<String> _below(Iterable<String> roots) sync* {
  final pending = [...roots];
  while (pending.isNotEmpty) {
    final List<FileSystemEntity> items;
    try {
      items = Directory(pending.removeLast()).listSync(followLinks: false);
    } on FileSystemException {
      continue;
    }
    for (final item in items) {
      if (item is Directory) pending.add(item.path);
      // A link to nothing has nothing to show.
      final leadsNowhere = item is Link && FileStat.statSync(item.path).type == FileSystemEntityType.notFound;
      if (!leadsNowhere) yield item.path;
    }
  }
}

/// Every file and folder below [roots] that passes [test], skipping what cannot be read.
List<FileEntry> _walk(Iterable<String> roots, {required bool Function(String path) test}) => [
  for (final path in _below(roots))
    if (test(path)) ?_read(path),
];

/// Files and folders below [roots] whose name fits [query], or with none the closest. Hidden ones are looked
/// through on their own, so that the list has an entry whether it shows them or not.
List<FileEntry> searchByName(List<String> roots, String query) {
  final shown = <String>[];
  final hidden = <String>[];
  for (final path in _below(roots)) {
    (p.basename(path).startsWith('.') ? hidden : shown).add(path);
  }
  return [
    for (final paths in [shown, hidden])
      for (final path in fuzzyFilter(query, paths, (path) => [p.basename(path)])) ?_read(path),
  ];
}

/// Files below [roots] of one [kind], or of any; hidden ones and caches (`.thumbnails`) are left out.
List<FileEntry> filesOfKind(List<String> roots, FileKind? kind) => [
  for (final entry in _walk(roots, test: (path) => kind == null || FileKind.of(path) == kind))
    if (!entry.isFolder && !entry.path.contains('/.')) entry,
];

/// How many files [paths] hold in all, and their size.
({int files, int bytes}) measure(List<String> paths) {
  var files = 0;
  var bytes = 0;
  for (final entry in [for (final path in paths) ?_read(path), ..._walk(paths, test: (_) => true)]) {
    if (entry.isFolder) continue;
    files++;
    bytes += entry.size;
  }
  return (files: files, bytes: bytes);
}

bool _exists(String path) => FileSystemEntity.typeSync(path) != FileSystemEntityType.notFound;

/// [name] inside [folder], or `name (1)` and so on when that is taken: nothing is ever overwritten.
String freePath(String folder, String name) {
  final extension = p.extension(name);
  final stem = p.basenameWithoutExtension(name);
  var path = p.join(folder, name);
  for (var i = 1; _exists(path); i++) {
    path = p.join(folder, '$stem ($i)$extension');
  }
  return path;
}

const int _chunk = 32 * 1024 * 1024;

/// One piece of a copy: a folder to make, or up to 32 MB of a file.
class CopyStep {
  const new folder(this.target) : source = null, offset = 0, length = 0, isLast = true;

  const new file({
    required String this.source,
    required this.target,
    required this.offset,
    required this.length,
    required this.isLast,
  });

  final String? source;
  final String target;
  final int offset;
  final int length;
  final bool isLast;

  /// Bytes land here first, so a copy cut short never looks finished.
  String get partial => '$target.kuhy-part';
}

/// The steps that copy [sources] into [folder].
List<CopyStep> planCopy(List<String> sources, String folder) {
  final steps = <CopyStep>[];
  void add(FileEntry entry, String target) {
    if (entry.isFolder) {
      steps.add(CopyStep.folder(target));
      for (final child in listFolder(entry.path)) {
        add(child, p.join(target, child.name));
      }
      return;
    }
    var offset = 0;
    do {
      final left = entry.size - offset;
      final length = left > _chunk ? _chunk : left;
      steps.add(
        CopyStep.file(
          source: entry.path,
          target: target,
          offset: offset,
          length: length,
          isLast: length == left,
        ),
      );
      offset += length;
    } while (offset < entry.size);
  }

  for (final source in sources) {
    if (folder == source || p.isWithin(source, folder)) {
      throw FileSystemException('A folder cannot go inside itself', source);
    }
    final entry = _read(source);
    if (entry != null) add(entry, freePath(folder, entry.name));
  }
  return steps;
}

void runCopyStep(CopyStep step) {
  final source = step.source;
  if (source == null) {
    Directory(step.target).createSync(recursive: true);
    return;
  }
  final input = File(source).openSync();
  final output = File(step.partial).openSync(mode: step.offset == 0 ? FileMode.write : FileMode.append);
  try {
    input.setPositionSync(step.offset);
    var left = step.length;
    while (left > 0) {
      final bytes = input.readSync(left > 1 << 20 ? 1 << 20 : left);
      if (bytes.isEmpty) break;
      output.writeFromSync(bytes);
      left -= bytes.length;
    }
  } finally {
    input.closeSync();
    output.closeSync();
  }
  if (step.isLast) {
    File(step.partial)
      ..setLastModifiedSync(File(source).lastModifiedSync())
      ..renameSync(step.target);
  }
}

/// Removes what an unfinished copy left behind.
void dropPartial(CopyStep step) {
  if (step.source != null && _exists(step.partial)) File(step.partial).deleteSync();
}

/// Renames what stays on the same volume and returns the rest, which has to be copied over.
List<String> moveWithinVolume(List<String> sources, String folder) {
  final rest = <String>[];
  for (final source in sources) {
    if (p.dirname(source) == folder) continue;
    if (folder == source || p.isWithin(source, folder)) {
      throw FileSystemException('A folder cannot go inside itself', source);
    }
    try {
      _rename(source, freePath(folder, p.basename(source)));
    } on FileSystemException {
      rest.add(source);
    }
  }
  return rest;
}

void _rename(String source, String target) => FileSystemEntity.isDirectorySync(source)
    ? Directory(source).renameSync(target)
    : File(source).renameSync(target);

void deleteAll(List<String> paths) {
  for (final path in paths) {
    if (_exists(path)) File(path).deleteSync(recursive: true);
  }
}

/// Why [name] cannot be used inside [folder], or null when it can.
String? nameError(String folder, String name) {
  if (name.isEmpty || name == '.' || name == '..') return 'Enter a name';
  if (RegExp(r'[/\\:*?"<>|]').hasMatch(name)) return r'A name cannot contain / \ : * ? " < > |';
  return _exists(p.join(folder, name)) ? 'This name is taken' : null;
}

void renameEntry(String path, String name) => _rename(path, p.join(p.dirname(path), name));

void createFolder(String folder, String name) => Directory(p.join(folder, name)).createSync();

/// Packs [sources] into a new zip in [folder].
void zipInto(List<String> sources, String folder) {
  final name = sources.length == 1 ? p.basenameWithoutExtension(sources.single) : 'Archive';
  final target = freePath(folder, '$name.zip');
  final encoder = ZipFileEncoder()..create('$target.kuhy-part');
  try {
    for (final source in sources) {
      if (FileSystemEntity.isDirectorySync(source)) {
        encoder.addDirectorySync(Directory(source), followLinks: false);
      } else {
        encoder.addFileSync(File(source));
      }
    }
  } finally {
    encoder.closeSync();
  }
  File('$target.kuhy-part').renameSync(target);
}

/// Unpacks the zip at [path] into a new folder next to it.
void unzip(String path) {
  final target = freePath(p.dirname(path), p.basenameWithoutExtension(path));
  final input = InputFileStream(path);
  try {
    final archive = ZipDecoder().decodeStream(input);
    if (archive.isEmpty) throw FileSystemException('This is not a zip file, or it is empty', path);
    Directory(target).createSync();
    extractArchiveToDiskSync(archive, target, throwOnError: true);
  } finally {
    input.closeSync();
  }
}
