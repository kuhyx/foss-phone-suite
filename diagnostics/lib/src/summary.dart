import 'package:kuhy_diagnostics/src/check.dart';
import 'package:kuhy_diagnostics/src/results.dart';
import 'package:material_ui/material_ui.dart';

/// One line on how things stand, and a way to the reasons when something failed.
class Summary extends StatelessWidget {
  const new({required this.results, required this.current, required this.onWhy, super.key});

  final Results results;

  /// The check that runs now.
  final Check? current;

  /// Gets the checks that failed.
  final ValueChanged<List<Check>> onWhy;

  @override
  Widget build(BuildContext context) {
    final failed = [
      for (final check in Check.values)
        if (results[check].outcome == Outcome.failed) check,
    ];
    return Row(
      children: [
        // On one line however much there is to say: the list below needs the height.
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(_status),
          ),
        ),
        if (failed.isNotEmpty && current == null)
          TextButton(
            style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
            onPressed: () => onWhy(failed),
            child: const Text('Why failed?'),
          ),
      ],
    );
  }

  String get _status {
    if (current case final check?) return 'Testing: ${check.title}. Let the phone lie still.';
    if (results.isEmpty) return 'Lay the phone on a table, then start.';
    return [
      for (final outcome in Outcome.values)
        if (results.count(outcome) case final count when count > 0) '$count ${outcome.label.toLowerCase()}',
    ].join(', ');
  }
}
