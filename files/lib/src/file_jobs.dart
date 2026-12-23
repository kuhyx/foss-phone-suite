import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';
import 'package:kuhy_files/src/disk.dart';

/// Runs blocking work somewhere: in another isolate for the app, in place for tests.
typedef Runner = Future<R> Function<R>(R Function() work);

/// Files picked with Copy or Move, waiting for Paste.
typedef Clip = ({List<String> paths, bool move});

/// What the user is told when [error] stopped a job.
String describeError(Object error) => switch (error) {
  FileSystemException(:final osError?) => osError.message,
  FileSystemException(:final message) => message,
  _ => 'This file is damaged or not supported',
};

// Top level, so the closures sent to the isolate capture nothing but their arguments.
Future<List<String>> _moveWithin(Runner run, Clip clip, String folder) =>
    run(() => moveWithinVolume(clip.paths, folder));
Future<List<CopyStep>> _plan(Runner run, List<String> paths, String folder) =>
    run(() => planCopy(paths, folder));
Future<void> _copy(Runner run, CopyStep step) => run(() => runCopyStep(step));
Future<void> _delete(Runner run, List<String> paths) => run(() => deleteAll(paths));
Future<void> _zip(Runner run, List<String> paths, String folder) => run(() => zipInto(paths, folder));
Future<void> _unzip(Runner run, String path) => run(() => unzip(path));

/// The one long job running at a time, and the clipboard.
class FileJobs extends ChangeNotifier {
  new({this.run = Isolate.run});

  final Runner run;
  Clip? _clip;
  String? _label;
  double? _progress;
  bool _cancelled = false;

  Clip? get clip => _clip;

  /// What is running, or null.
  String? get label => _label;

  /// How far it is from 0 to 1, or null when that is unknown.
  double? get progress => _progress;

  void pick(List<String> paths, {required bool move}) {
    _clip = (paths: paths, move: move);
    notifyListeners();
  }

  void dropClip() {
    _clip = null;
    notifyListeners();
  }

  void cancel() => _cancelled = true;

  /// Puts the clipboard into [folder]. Like every job, returns the error to show, or null.
  Future<String?> paste(String folder) async {
    final clip = _clip;
    if (clip == null) return null;
    return await _job(clip.move ? 'Moving' : 'Copying', () async {
      final paths = clip.move ? await _moveWithin(run, clip, folder) : clip.paths;
      final done = await _copyAll(await _plan(run, paths, folder));
      if (done && clip.move) await _delete(run, paths);
      if (done) _clip = null;
    });
  }

  Future<bool> _copyAll(List<CopyStep> steps) async {
    final total = steps.fold(0, (sum, step) => sum + step.length);
    var copied = 0;
    for (final step in steps) {
      try {
        if (_cancelled) {
          dropPartial(step);
          return false;
        }
        await _copy(run, step);
      } on FileSystemException {
        dropPartial(step);
        rethrow;
      }
      copied += step.length;
      _progress = total == 0 ? null : copied / total;
      notifyListeners();
    }
    return true;
  }

  Future<String?> delete(List<String> paths) => _job('Deleting', () => _delete(run, paths));

  Future<String?> zip(List<String> paths, String folder) =>
      _job('Compressing', () => _zip(run, paths, folder));

  Future<String?> extract(String path) => _job('Extracting', () => _unzip(run, path));

  Future<String?> _job(String label, Future<void> Function() work) async {
    if (_label != null) return 'Wait until the current job is done';
    _label = label;
    _progress = null;
    _cancelled = false;
    notifyListeners();
    try {
      await work();
      return null;
    } on FileSystemException catch (e) {
      return describeError(e);
    } on ArchiveException catch (e) {
      return describeError(e);
    } finally {
      _label = null;
      notifyListeners();
    }
  }
}
