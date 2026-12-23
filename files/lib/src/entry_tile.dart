import 'dart:io';

import 'package:design_system/design_system.dart';
import 'package:kuhy_files/src/entry.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_kit/suite_kit.dart';

/// One file or folder, as a row or as a grid cell.
class EntryTile extends StatelessWidget {
  const new({
    required this.entry,
    required this.grid,
    required this.selected,
    required this.location,
    required this.onTap,
    required this.onLongPress,
    super.key,
  });

  final FileEntry entry;
  final bool grid;
  final bool selected;
  final String? location;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    if (!grid) {
      final size = entry.isFolder ? '' : '${formatBytes(entry.size)}, ';
      return ListTile(
        selected: selected,
        leading: SizedBox.square(dimension: 40, child: _picture(context, 40)),
        title: Text(entry.name, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          '$size${formatDayTime(entry.modified, now: DateTime.now())}${location == null ? '' : '\n$location'}',
        ),
        onTap: onTap,
        onLongPress: onLongPress,
      );
    }
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xs),
        child: Column(
          children: [
            Expanded(
              child: SizedBox(width: double.infinity, child: _picture(context, 130)),
            ),
            Text(entry.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
    );
  }

  Widget _picture(BuildContext context, double width) {
    if (selected) return Icon(Icons.check_circle, color: Theme.of(context).colorScheme.primary);
    final icon = Icon(entry.isFolder ? Icons.folder : entry.kind.icon);
    if (entry.isFolder || entry.kind != FileKind.image) return icon;
    return Image.file(
      File(entry.path),
      fit: BoxFit.cover,
      cacheWidth: (width * MediaQuery.devicePixelRatioOf(context)).round(),
      errorBuilder: (_, _, _) => icon,
    );
  }
}
