import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';
import 'package:suite_phone/sms/relay/qr_view.dart';

import '../support/pump.dart';

void main() {
  /// Whether each square of the picture is dark, from the edge inwards.
  Future<List<List<bool>>> squares(WidgetTester tester, int count) async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const Key('picture')),
    );
    late ByteData bytes;
    late ui.Image image;
    await tester.runAsync(() async {
      image = await boundary.toImage();
      bytes = (await image.toByteData())!;
    });
    addTearDown(image.dispose);
    final side = image.width / count;
    bool dark(int row, int column) {
      final x = ((column + 0.5) * side).floor();
      final y = ((row + 0.5) * side).floor();
      return bytes.getUint8((y * image.width + x) * 4) < 128;
    }

    return [
      for (var row = 0; row < count; row++)
        [for (var column = 0; column < count; column++) dark(row, column)],
    ];
  }

  Future<void> show(WidgetTester tester, String text) => tester.pumpWidget(
    MaterialApp(
      theme: ThemeData.dark(),
      home: Center(
        child: RepaintBoundary(
          key: const Key('picture'),
          child: SizedBox(width: 370, child: QrView(text)),
        ),
      ),
    ),
  );

  testWidgets('draws the code with a white edge, also in the dark', (
    tester,
  ) async {
    tester.look(Look.portrait);
    for (final text in ['https://example.org/a', 'https://example.org/b']) {
      await show(tester, text);
      final code = QrImage(
        QrCode.fromData(data: text, errorCorrectLevel: QrErrorCorrectLevel.L),
      );
      final count = code.moduleCount + 8;
      final drawn = await squares(tester, count);
      for (var row = 0; row < count; row++) {
        for (var column = 0; column < count; column++) {
          final inside =
              row >= 4 && row < count - 4 && column >= 4 && column < count - 4;
          expect(
            drawn[row][column],
            inside && code.isDark(row - 4, column - 4),
            reason: '$text row $row column $column',
          );
        }
      }
    }
    expect(find.bySemanticsLabel('QR code'), findsOneWidget);
  });
}
