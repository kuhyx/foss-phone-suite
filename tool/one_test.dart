import 'dart:io';

/// Writes `build/one_test.dart`, which runs every test file as one program.
///
/// `flutter test` compiles, starts and measures each file on its own. As one
/// program that is paid once. Each file stays in a group with its name, so a
/// failure still says where it is and `setUp` stays with its file.
void main() {
  final files = [
    for (final entry in Directory('test').listSync(recursive: true))
      if (entry is File && entry.path.endsWith('_test.dart')) entry.path,
  ]..sort();
  final lines = StringBuffer("import 'package:flutter_test/flutter_test.dart';\n");
  for (final (i, file) in files.indexed) {
    lines.writeln("import '../$file' as t$i;");
  }
  lines.writeln('\nvoid main() {');
  for (final (i, file) in files.indexed) {
    lines.writeln("  group('$file', t$i.main);");
  }
  lines.writeln('}');
  File('build/one_test.dart')
    ..createSync(recursive: true)
    ..writeAsStringSync('$lines');
}
