import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

/// Kotlin puts this before every path on the hidden screen: without [HiddenDisk] such a path leads nowhere.
const _prefix = '/hidden';

/// The phone's files on the hidden screen (packages/hidden_screen): all that is not reading is refused.
final class HiddenDisk extends IOOverrides {
  /// Runs [work] in another isolate, which would not have the guard of this one.
  static Future<R> run<R>(R Function() work) =>
      Isolate.run(() => IOOverrides.runWithIOOverrides(work, HiddenDisk()));

  String _real(String path) => path.startsWith('$_prefix/') ? path.substring(_prefix.length) : path;

  @override
  File createFile(String path) => _HiddenFile(path, super.createFile(_real(path)));

  @override
  Directory createDirectory(String path) => _HiddenFolder(path, super.createDirectory(_real(path)));

  @override
  Link createLink(String path) => _HiddenLink(path);

  @override
  FileStat statSync(String path) => super.statSync(_real(path));

  @override
  FileSystemEntityType fseGetTypeSync(String path, bool followLinks) =>
      super.fseGetTypeSync(_real(path), followLinks);
}

abstract class _Hidden implements FileSystemEntity {
  new(this.path);

  @override
  final String path;

  @override
  Never noSuchMethod(Invocation _) => _refuse();

  Never _refuse() => throw FileSystemException('The hidden screen only looks.', path);
}

class _HiddenFile extends _Hidden implements File {
  new(super.path, this._file);

  final File _file;

  @override
  Future<int> length() => _file.length();

  @override
  Future<Uint8List> readAsBytes() => _file.readAsBytes();

  @override
  RandomAccessFile openSync({FileMode mode = FileMode.read}) =>
      mode == FileMode.read ? _file.openSync() : _refuse();
}

class _HiddenFolder extends _Hidden implements Directory {
  new(super.path, this._folder);

  final Directory _folder;

  @override
  List<FileSystemEntity> listSync({bool recursive = false, bool followLinks = true}) => [
    for (final item in _folder.listSync(recursive: recursive, followLinks: followLinks))
      switch (item) {
        Directory() => _HiddenFolder('$_prefix${item.path}', item),
        Link() => _HiddenLink('$_prefix${item.path}'),
        _ => _HiddenFile('$_prefix${item.path}', item as File),
      },
  ];
}

class _HiddenLink extends _Hidden implements Link {
  new(super.path);
}
