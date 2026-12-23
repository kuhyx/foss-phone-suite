import 'package:kuhy_diagnostics/src/check.dart';
import 'package:kuhy_diagnostics/src/device.dart';
import 'package:kuhy_diagnostics/src/results.dart';

/// The results as text, for a buyer, a seller or a repair shop.
String report(Results results, PhoneInfo phone, DateTime now) {
  final width = Outcome.values.map((outcome) => outcome.label.length).reduce((a, b) => a > b ? a : b);
  final lines = [
    for (final check in Check.values)
      if (results[check] case Result(:final outcome, :final note))
        '${outcome.label.padRight(width)}  ${check.title}${note.isEmpty ? '' : ': $note'}',
  ];
  return '''
Diagnostics report
${phone.name}, Android ${phone.android}, security patch ${phone.patch}
${now.toIso8601String().substring(0, 16).replaceFirst('T', ' ')}

${lines.join('\n')}
''';
}
