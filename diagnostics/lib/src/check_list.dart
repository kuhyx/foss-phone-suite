import 'package:design_system/design_system.dart';
import 'package:kuhy_diagnostics/src/check.dart';
import 'package:kuhy_diagnostics/src/plan.dart';
import 'package:kuhy_diagnostics/src/results.dart';
import 'package:material_ui/material_ui.dart';

/// Every check in two columns that share the height they get, so nothing scrolls.
class CheckList extends StatelessWidget {
  const new({
    required this.results,
    required this.plan,
    required this.current,
    required this.onTap,
    super.key,
  });

  final Results results;
  final Plan plan;

  /// The check that runs now; no other can be started meanwhile.
  final Check? current;
  final ValueChanged<Check> onTap;

  @override
  Widget build(BuildContext context) {
    final columns = [
      for (final handsOn in [false, true])
        [
          for (final check in Check.values)
            if (check.handsOn == handsOn) check,
        ],
    ];
    final rows = columns.map((checks) => checks.length).reduce((a, b) => a > b ? a : b);
    return Row(
      children: [
        for (final (index, checks) in columns.indexed)
          Expanded(
            // The titles on the right are longer.
            flex: 5 + index,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                  child: SectionHeader(index == 0 ? 'By itself' : 'With your help'),
                ),
                for (final check in checks) Expanded(child: _row(context, check)),
                // Keeps the rows of both columns level.
                if (checks.length < rows) Spacer(flex: rows - checks.length),
              ],
            ),
          ),
      ],
    );
  }

  Widget _row(BuildContext context, Check check) {
    final color = plan.includes(check) ? null : Theme.of(context).disabledColor;
    return MergeSemantics(
      child: InkWell(
        key: ValueKey(check),
        onTap: current == null ? () => onTap(check) : null,
        borderRadius: BorderRadius.circular(AppSpacing.sm),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          child: Row(
            spacing: AppSpacing.sm,
            children: [
              Icon(check.icon, size: 20, color: color ?? Theme.of(context).colorScheme.onSurfaceVariant),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(check.title, style: TextStyle(color: color)),
                ),
              ),
              if (check == current)
                const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
              else
                OutcomeIcon(results[check].outcome),
            ],
          ),
        ),
      ),
    );
  }
}

class OutcomeIcon extends StatelessWidget {
  const new(this.outcome, {super.key});

  final Outcome outcome;

  @override
  Widget build(BuildContext context) => Icon(
    outcome.icon,
    size: 20,
    semanticLabel: outcome.label,
    color: switch (outcome) {
      Outcome.passed => context.statusColors.success,
      Outcome.failed => context.statusColors.danger,
      _ => Theme.of(context).disabledColor,
    },
  );
}

/// Tells how [checks] ended and why. True when the user wants to test them again.
Future<bool> showResults(BuildContext context, List<Check> checks, Results results) async =>
    await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.md,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppSpacing.md,
                    children: [for (final check in checks) _reason(context, check, results[check])],
                  ),
                ),
              ),
              FilledButton.tonal(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Test again'),
              ),
            ],
          ),
        ),
      ),
    ) ??
    false;

Widget _reason(BuildContext context, Check check, Result result) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  spacing: AppSpacing.xs,
  children: [
    Text(check.title, style: Theme.of(context).textTheme.titleMedium),
    Row(
      spacing: AppSpacing.sm,
      children: [
        ExcludeSemantics(child: OutcomeIcon(result.outcome)),
        Text(result.outcome.label),
      ],
    ),
    if (result.note.isNotEmpty) Text(result.note),
  ],
);
