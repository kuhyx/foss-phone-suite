import 'package:design_system/design_system.dart';
import 'package:kuhy_diagnostics/src/check.dart';
import 'package:material_ui/material_ui.dart';

extension Leave on BuildContext {
  /// Ends the check on this page. Does nothing when it ended already.
  void leave(Result result) {
    if (ModalRoute.of(this)!.isCurrent) Navigator.of(this).pop(result);
  }
}

/// The frame of a hands-on check: what to do, how it goes, and a way past it.
class CheckPage extends StatelessWidget {
  const new({required this.check, required this.body, this.actions = const [], super.key});

  final Check check;
  final Widget body;

  /// Under the body, one below the other.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => AppPage(
    name: check.title,
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(check.title, style: Theme.of(context).textTheme.titleLarge),
            Text(check.hint!, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: AppSpacing.md),
            Expanded(child: body),
            for (final action in actions)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.sm),
                child: action,
              ),
            TextButton(onPressed: () => context.leave(Result.skipped), child: const Text('Skip')),
          ],
        ),
      ),
    ),
  );
}

/// A check that passes by itself once everything in [ticks] was seen.
class TickPage extends StatelessWidget {
  const new({required this.check, required this.ticks, super.key});

  final Check check;
  final Map<String, bool> ticks;

  @override
  Widget build(BuildContext context) {
    final missing = [
      for (final MapEntry(key: what, value: seen) in ticks.entries)
        if (!seen) what,
    ];
    return CheckPage(
      check: check,
      body: ListView(
        children: [
          for (final MapEntry(key: what, value: seen) in ticks.entries)
            ListTile(
              leading: Icon(
                seen ? Outcome.passed.icon : Outcome.untested.icon,
                color: seen ? context.statusColors.success : null,
              ),
              title: Text(what),
            ),
        ],
      ),
      actions: [
        OutlinedButton(
          onPressed: () => context.leave(Result.failed('Unseen: ${missing.join(', ').toLowerCase()}')),
          child: const Text('Broken'),
        ),
      ],
    );
  }
}

/// Asks what only the user can tell.
class Verdict extends StatelessWidget {
  const new({required this.question, this.failed = '', super.key});

  final String question;

  /// What a No means.
  final String failed;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(question, textAlign: TextAlign.center),
      const SizedBox(height: AppSpacing.sm),
      Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => context.leave(Result.failed(failed)),
              child: const Text('No'),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: FilledButton(
              onPressed: () => context.leave(const Result.passed()),
              child: const Text('Yes'),
            ),
          ),
        ],
      ),
    ],
  );
}
