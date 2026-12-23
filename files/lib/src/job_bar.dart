import 'package:design_system/design_system.dart';
import 'package:kuhy_files/src/file_jobs.dart';
import 'package:material_ui/material_ui.dart';

/// Below the list: the running job, or Paste while files wait on the clipboard.
class JobBar extends StatelessWidget {
  const new({required this.jobs, required this.onPaste, super.key});

  final FileJobs jobs;

  /// Null where nothing can be put.
  final VoidCallback? onPaste;

  @override
  Widget build(BuildContext context) {
    final label = jobs.label;
    final clip = jobs.clip;
    if (label == null && clip == null) return const SizedBox.shrink();
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
          child: Row(
            children: label != null
                ? [
                    Text(label),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(child: LinearProgressIndicator(value: jobs.progress)),
                    if (clip != null) TextButton(onPressed: jobs.cancel, child: const Text('Stop')),
                  ]
                : [
                    Expanded(child: Text('${clip!.paths.length} to ${clip.move ? 'move' : 'copy'}')),
                    TextButton(onPressed: jobs.dropClip, child: const Text('Cancel')),
                    FilledButton(onPressed: onPaste, child: const Text('Paste here')),
                  ],
          ),
        ),
      ),
    );
  }
}
