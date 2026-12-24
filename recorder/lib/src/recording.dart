import 'package:fuzzy_search/fuzzy_search.dart';
import 'package:path/path.dart' as p;

/// One finished recording in the phone's Recordings folder.
class Recording {
  const new({required this.path, required this.duration, required this.size, required this.modified});

  factory of(Map<Object?, Object?> raw) => Recording(
    path: raw['path']! as String,
    duration: Duration(milliseconds: raw['durationMs']! as int),
    size: raw['size']! as int,
    modified: DateTime.fromMillisecondsSinceEpoch(raw['modifiedMs']! as int),
  );

  final String path;
  final Duration duration;
  final int size;
  final DateTime modified;

  String get name => p.basenameWithoutExtension(path);

  /// Where this recording lives once it is called [name].
  String renamed(String name) => p.join(p.dirname(path), '$name.m4a');
}

enum RecordingOrder {
  newest('Newest first'),
  oldest('Oldest first'),
  name('Name'),
  longest('Longest first');

  new(this.label);

  final String label;
}

/// Those of [recordings] whose name fits [query], in [order]; with none, the closest.
List<Recording> arrange(List<Recording> recordings, RecordingOrder order, String query) =>
    fuzzyFilter(query, recordings, (recording) => [recording.name])..sort(
      (a, b) => switch (order) {
        RecordingOrder.newest => b.modified.compareTo(a.modified),
        RecordingOrder.oldest => a.modified.compareTo(b.modified),
        RecordingOrder.name => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        RecordingOrder.longest => b.duration.compareTo(a.duration),
      },
    );
