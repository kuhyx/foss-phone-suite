import 'dart:io';

/// One finished recording; [sound] is what the browser keeps of it.
class SiteSound<S> {
  const new({required this.sound, required this.size, required this.duration, required this.modified});

  final S sound;
  final int size;
  final Duration duration;
  final DateTime modified;
}

/// The recordings of a browser, which has no folders: once this is `IOOverrides.global`, the app finds, renames and
/// deletes them as files all the same.
final class SiteFolder<S> extends IOOverrides {
  new(this._keep);

  static const _path = '/Recordings/Recorder';

  /// Writes changes for good. No sound under a path means it was deleted.
  final Future<void> Function(Map<String, SiteSound<S>?> changes) _keep;

  /// What was last read or changed, by path.
  Map<String, SiteSound<S>> sounds = {};

  /// The answer to the app's `list`.
  List<Map<String, Object>> list() => [
    for (final MapEntry(key: path, value: sound) in sounds.entries)
      {
        'path': path,
        'durationMs': sound.duration.inMilliseconds,
        'size': sound.size,
        'modifiedMs': sound.modified.millisecondsSinceEpoch,
      },
  ];

  /// Keeps [sound] under the time it was finished, like the phone does, and gives its path.
  Future<String> add(SiteSound<S> sound) async {
    String two(int number) => '$number'.padLeft(2, '0');
    final SiteSound(modified: at) = sound;
    final day = '${at.year}-${two(at.month)}-${two(at.day)}';
    final path = '$_path/$day ${two(at.hour)}.${two(at.minute)}.${two(at.second)}.m4a';
    await _keep({path: sound});
    sounds[path] = sound;
    return path;
  }

  @override
  File createFile(String path) => _SiteFile(this, path);

  void _change(Map<String, SiteSound<S>?> changes) {
    for (final MapEntry(key: path, value: sound) in changes.entries) {
      sound == null ? sounds.remove(path) : sounds[path] = sound;
    }
    // Should this fail, the list the app reads next shows what is really there.
    _keep(changes).ignore();
  }
}

/// As much of a file as the app uses.
class _SiteFile<S> implements File {
  new(this._folder, this.path);

  final SiteFolder<S> _folder;

  @override
  final String path;

  @override
  bool existsSync() => _folder.sounds.containsKey(path);

  @override
  File renameSync(String newPath) {
    _folder._change({newPath: _sound, path: null});
    return _folder.createFile(newPath);
  }

  @override
  void deleteSync({bool recursive = false}) {
    _sound;
    _folder._change({path: null});
  }

  SiteSound<S> get _sound =>
      _folder.sounds[path] ?? (throw FileSystemException('This recording is gone', path));

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
