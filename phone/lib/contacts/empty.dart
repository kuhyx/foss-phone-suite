import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

/// An [EmptyState] that scrolls where the keyboard or large text leaves too
/// little room for it.
class Empty extends StatelessWidget {
  const new({
    required this.icon,
    required this.title,
    required this.message,
    super.key,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      child: EmptyState(icon: icon, title: title, message: message),
    ),
  );
}
