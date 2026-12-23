import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Scrolls and taps the way a finger does while the keyboard is open.
/// `scrollUntilVisible` and `ensureVisible` also find what the keyboard covers.
extension Finger on WidgetTester {
  /// Where the keyboard begins.
  double get room =>
      (view.physicalSize.height - view.viewInsets.bottom) /
      view.devicePixelRatio;

  /// Drags the list from its lowest visible place.
  Future<void> swipe(double dy) async {
    final list = getRect(find.byType(CustomScrollView));
    final from = Offset(list.center.dx, min(list.bottom, room) - 8);
    await dragFrom(from, Offset(0, dy));
    await pumpAndSettle();
  }

  bool isAboveKeyboard(Finder finder) =>
      finder.hitTestable().evaluate().isNotEmpty &&
      getRect(finder).bottom <= room;

  /// Scrolls down to [row].
  Future<void> reachRow(Finder row) async {
    for (var i = 0; i < 60 && !isAboveKeyboard(row); i++) {
      await swipe(-40);
    }
    expect(isAboveKeyboard(row), isTrue, reason: '$row is out of reach');
  }

  Future<void> tapRow(Finder row) async {
    await reachRow(row);
    await tap(row);
    await pumpAndSettle();
  }

  /// Types into the field above the list, which may have scrolled away.
  Future<void> typeAbove(String text) async {
    final field = find.byType(TextField);
    if (field.hitTestable().evaluate().isEmpty) await swipe(120);
    expect(isAboveKeyboard(field), isTrue);
    await enterText(field, text);
    await pumpAndSettle();
  }
}
