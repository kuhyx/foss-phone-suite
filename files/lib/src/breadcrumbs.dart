import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

/// The way from [root] down to [folder]; each part opens its folder.
class Breadcrumbs extends StatelessWidget {
  const new({required this.root, required this.title, required this.folder, required this.onOpen, super.key});

  final String root;

  /// What [root] is called.
  final String title;
  final String folder;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final below = p.split(p.relative(folder, from: root)).where((part) => part != '.').toList();
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      reverse: true,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      child: Row(
        children: [
          TextButton(onPressed: () => onOpen(root), child: Text(title)),
          for (final (i, part) in below.indexed) ...[
            const Icon(Icons.chevron_right, size: 16),
            TextButton(onPressed: () => onOpen(p.joinAll([root, ...below.take(i + 1)])), child: Text(part)),
          ],
        ],
      ),
    );
  }
}
