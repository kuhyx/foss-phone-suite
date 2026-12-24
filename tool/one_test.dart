import 'dart:io';

import 'part.dart';

/// More tests than this are worth a second program, which then runs on a second core.
/// A third gains nothing on GitHub's runners (two cores), and a small app loses by a second one.
const _big = 200;

/// Writes `build/one_test/N.dart`, which run every test file as one program, or two for a big app.
///
/// `flutter test` compiles, starts and measures each file on its own. As one
/// program that is paid once. Each file stays in a group with its name, so a
/// failure still says where it is and `setUp` stays with its file.
void main(List<String> args) {
  final part = Part(args.firstOrNull);
  final files = [
    for (final entry in Directory('test').listSync(recursive: true))
      if (entry is File && entry.path.endsWith('_test.dart') && part.has(entry.path))
        (path: entry.path, tests: _tests(entry)),
  ]..sort((a, b) => a.tests == b.tests ? a.path.compareTo(b.path) : b.tests - a.tests);

  // The file with the most tests first, always into the program that has the fewest.
  final all = files.fold(0, (sum, file) => sum + file.tests);
  final programs = [
    for (var i = 0; i < (all > _big ? 2 : 1); i++) (files: <String>[], tests: <int>[0]),
  ];
  for (final file in files) {
    final program = programs.reduce((a, b) => b.tests.first < a.tests.first ? b : a);
    program.files.add(file.path);
    program.tests.first += file.tests;
  }

  final out = Directory('build/one_test');
  if (out.existsSync()) out.deleteSync(recursive: true);
  out.createSync(recursive: true);
  for (final (i, program) in programs.indexed) {
    if (program.files.isNotEmpty)
      File('${out.path}/$i.dart').writeAsStringSync(_program(program.files..sort()));
  }
}

int _tests(File file) => RegExp(r'\btest(Widgets)?\(').allMatches(file.readAsStringSync()).length;

String _program(List<String> files) {
  final lines = StringBuffer("import 'package:flutter_test/flutter_test.dart';\n");
  for (final (i, file) in files.indexed) {
    lines.writeln("import '../../$file' as t$i;");
  }
  lines.writeln('\nvoid main() {');
  for (final (i, file) in files.indexed) {
    lines.writeln("  group('$file', t$i.main);");
  }
  lines.writeln('}');
  return '$lines';
}
