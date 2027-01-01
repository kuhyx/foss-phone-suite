import 'dart:io';

import 'part.dart';

/// Prints what `coverage/lcov.info` leaves out and fails under 100 %.
///
/// Files no test imports are missing from the report, so they count as gaps.
/// A file of nothing but exports and constant texts has no line to run and does not count.
void main(List<String> args) {
  final part = Part(args.firstOrNull ?? '');
  final gaps = <String>[];
  final seen = <String>{};
  var file = '';
  for (final line in File('coverage/lcov.info').readAsLinesSync()) {
    if (line.startsWith('SF:')) {
      file = line.substring(3);
      if (part.has(file)) seen.add(file);
    } else if (seen.contains(file) && line.startsWith('DA:') && line.endsWith(',0')) {
      gaps.add('$file:${line.substring(3).split(',').first}');
    }
  }
  final sources = Directory('lib').listSync(recursive: true).whereType<File>();
  for (final source in sources.where((f) => f.path.endsWith('.dart') && part.has(f.path))) {
    if (!seen.contains(source.path) && !_nothingToRun(source)) gaps.add('${source.path}: never loaded');
  }
  if (gaps.isEmpty) {
    stdout.writeln('Coverage is 100 % of ${seen.length} files.');
    return;
  }
  stdout.writeln('Not covered:\n${gaps.join('\n')}');
  exitCode = 1;
}

bool _nothingToRun(File source) => source
    .readAsLinesSync()
    .where((line) => !line.trimLeft().startsWith('//'))
    .join(' ')
    .replaceAll(RegExp(r"'(\\.|[^'\\])*'"), '')
    .split(';')
    .every(
      (statement) =>
          RegExp(r'^\s*(|library|export( (show|hide) [\w, ]+)?|const String \w+ =)\s*$')
              .hasMatch(statement.replaceAll(RegExp(' +'), ' ')),
    );
