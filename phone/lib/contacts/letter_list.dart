import 'dart:math';

import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/contacts/fold.dart';
import 'package:suite_phone/sms/thread_row.dart' show listPadding;

/// Rows of one height with the alphabet down the side.
class LetterList extends StatefulWidget {
  const new({
    required this.names,
    required this.itemBuilder,
    this.skip = 0,
    super.key,
  });

  /// One name per row, in list order.
  final List<String> names;
  final Widget Function(BuildContext, int) itemBuilder;

  /// Rows at the top (favourites) the letters do not jump into.
  final int skip;

  @override
  State<LetterList> createState() => _LetterListState();
}

class _LetterListState extends State<LetterList> {
  final _scroll = ScrollController();

  /// The letter a key went to last.
  int _at = -1;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final extent = max(
      56,
      MediaQuery.textScalerOf(context).scale(40) + 24,
    ).toDouble();
    final first = <String, int>{};
    for (var i = widget.skip; i < widget.names.length; i++) {
      first.putIfAbsent(indexLetter(widget.names[i]), () => i);
    }
    final letters = first.keys.toList();

    void go(int index) {
      if (letters.isEmpty || !_scroll.hasClients) return;
      final i = _at = index.clamp(0, letters.length - 1);
      _scroll.jumpTo(
        min(first[letters[i]]! * extent, _scroll.position.maxScrollExtent),
      );
    }

    void jump(double y, double height) =>
        go((y / height * letters.length).floor());

    return Row(
      children: [
        Expanded(
          child: ListView.builder(
            controller: _scroll,
            padding: listPadding(context),
            itemExtent: extent,
            itemCount: widget.names.length,
            itemBuilder: widget.itemBuilder,
          ),
        ),
        if (letters.length > 1)
          LayoutBuilder(
            builder: (context, box) {
              final height = min(box.maxHeight, letters.length * 24.0);
              // Enter and the arrows go from letter to letter.
              return CallbackShortcuts(
                bindings: {
                  const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
                      go(_at + 1),
                  const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
                      go(_at - 1),
                },
                child: AppTap(
                  label: 'Jump to letter',
                  onTap: () => go((_at + 1) % letters.length),
                  child: GestureDetector(
                    excludeFromSemantics: true,
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (d) => jump(d.localPosition.dy, height),
                    onVerticalDragUpdate: (d) =>
                        jump(d.localPosition.dy, height),
                    child: SizedBox(
                      width: 28,
                      height: height,
                      child: Column(
                        children: [
                          for (final letter in letters)
                            Expanded(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(letter),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}
