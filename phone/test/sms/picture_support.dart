import 'package:design_system/design_system.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/pump.dart';

extension PictureSupport on WidgetTester {
  /// Shows [children] below each other, as wide as a bubble may be.
  Future<void> showInBubble(
    List<Widget> children, {
    Look look = Look.portrait,
  }) async {
    this.look(look);
    await pumpWidget(
      MaterialApp(
        theme: buildLightTheme(),
        darkTheme: buildDarkTheme(),
        home: Scaffold(
          body: SafeArea(
            child: SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: look.size.width * 0.8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: children,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await pumpAndSettle();
  }

  /// Decoding happens outside of the test's own clock, in several steps.
  Future<void> decodePictures() async {
    for (var i = 0; i < 5; i++) {
      await runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await pumpAndSettle();
    }
  }
}
