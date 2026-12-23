import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/sms/thread_row.dart';

/// A search field above the rows it filters. It scrolls away with them and
/// comes back when they are scrolled back: held sideways, a phone has no room
/// above the keyboard for a field and a row.
class SearchList extends StatelessWidget {
  const new({
    required this.controller,
    required this.field,
    required this.rows,
    super.key,
  });

  final ScrollController controller;
  final Widget field;

  /// A sliver.
  final Widget rows;

  @override
  Widget build(BuildContext context) => CustomScrollView(
    controller: controller,
    // Makes room for the rows. Also, a field that keeps the focus takes it back
    // when the user returns from a row, and scrolls the list up to itself.
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    slivers: [
      SliverFloatingHeader(
        // The rows pass below it.
        child: ColoredBox(
          color: Theme.of(context).scaffoldBackgroundColor,
          child: field,
        ),
      ),
      SliverPadding(padding: listPadding(context), sliver: rows),
    ],
  );
}
