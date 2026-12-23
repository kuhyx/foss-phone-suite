import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

typedef SheetAction = ({IconData icon, String label, VoidCallback run});

/// Offers [actions] at the bottom of the screen and runs the chosen one.
Future<void> showActions(
  BuildContext context,
  List<SheetAction> actions, {
  String title = '',
}) async {
  final chosen = await showModalBottomSheet<SheetAction>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (title.isNotEmpty)
              Padding(
                padding: const EdgeInsets.all(AppSpacing.sm),
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            for (final action in actions)
              ListTile(
                leading: Icon(action.icon),
                title: Text(action.label),
                onTap: () => Navigator.pop(context, action),
              ),
          ],
        ),
      ),
    ),
  );
  if (context.mounted) chosen?.run();
}
