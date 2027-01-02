import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// Scrolls what a keyboard is on out from under the buttons that float over a
/// page, and a header that floats over a list: a list scrolls a focused row
/// just into view, which is where they are (WCAG 2.4.12). Goes into
/// `MaterialApp.builder`, so it holds on every page.
class ClearFocus extends StatefulWidget {
  /// Watches the focus of everything in [child].
  const new({required this.child, super.key});

  /// The app.
  final Widget child;

  /// For `MaterialApp.builder`.
  static Widget builder(BuildContext context, Widget? child) => ClearFocus(child: child!);

  @override
  State<ClearFocus> createState() => _ClearFocusState();
}

class _ClearFocusState extends State<ClearFocus> {
  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_focused);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_focused);
    super.dispose();
  }

  void _focused() {
    final focus = FocusManager.instance.primaryFocus;
    // A finger can scroll for itself.
    if (FocusManager.instance.highlightMode == FocusHighlightMode.touch) return;
    // After the frame: the list has then scrolled the row into view.
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => _clear(focus))
      ..ensureVisualUpdate();
  }

  void _clear(FocusNode? focus) {
    final context = focus?.context;
    if (context == null || !context.mounted) return;
    final scrollable = Scrollable.maybeOf(context, axis: Axis.vertical);
    final scaffold = Scaffold.maybeOf(context);
    if (scrollable == null || scaffold == null) return;
    final row = focus!.rect;
    var lift = 0.0;
    void visit(Element element) {
      final widget = element.widget;
      // What scrolls along does not float over the row.
      if (widget is Scrollable) return;
      if (widget is FloatingActionButton || identical(widget, scaffold.widget.floatingActionButton)) {
        final box = element.renderObject! as RenderBox;
        final button = box.localToGlobal(Offset.zero) & box.size;
        if (button.overlaps(row)) lift = max(lift, row.bottom - button.top);
      } else {
        element.visitChildren(visit);
      }
    }

    scaffold.context.visitChildElements(visit);
    if (lift == 0) lift = -_under(context, scrollable, row);
    if (lift == 0) return;
    final position = scrollable.position;
    final up = position.axisDirection == AxisDirection.up;
    position.jumpTo(
      (position.pixels + (up ? -lift : lift)).clamp(position.minScrollExtent, position.maxScrollExtent),
    );
  }

  /// How much of [row] lies under a floating header of the list it is in.
  double _under(BuildContext context, ScrollableState scrollable, Rect row) {
    // What is in the header is on top of it.
    if (context.findAncestorWidgetOfExactType<SliverFloatingHeader>() != null) return 0;
    var under = 0.0;
    void visit(Element element) {
      final widget = element.widget;
      if (widget is Scrollable) return;
      if (widget is! SliverFloatingHeader) {
        element.visitChildren(visit);
        return;
      }
      final sliver = element.renderObject! as RenderSliver;
      if (sliver.geometry!.paintExtent == 0) return;
      sliver.visitChildren((child) {
        final box = child as RenderBox;
        final header = box.localToGlobal(Offset.zero) & box.size;
        if (header.overlaps(row)) under = header.bottom - row.top;
      });
    }

    scrollable.context.visitChildElements(visit);
    return under;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
