import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';

/// [text] as a QR code, black on white also in the dark theme: cameras expect
/// it that way.
class QrView extends StatelessWidget {
  const new(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'QR code',
    image: true,
    child: AspectRatio(
      aspectRatio: 1,
      child: CustomPaint(
        painter: _Painter(
          QrImage(
            QrCode.fromData(
              data: text,
              errorCorrectLevel: QrErrorCorrectLevel.L,
            ),
          ),
        ),
      ),
    ),
  );
}

class _Painter extends CustomPainter {
  const new(this._code);

  /// The white edge a code needs, in its squares.
  static const _edge = 4;

  final QrImage _code;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    // Without soft edges there are no lines between the squares.
    final black = Paint()
      ..color = Colors.black
      ..isAntiAlias = false;
    final count = _code.moduleCount;
    final side = size.width / (count + 2 * _edge);
    for (var row = 0; row < count; row++) {
      for (var column = 0; column < count; column++) {
        if (!_code.isDark(row, column)) continue;
        canvas.drawRect(
          Rect.fromLTWH(
            (column + _edge) * side,
            (row + _edge) * side,
            side,
            side,
          ),
          black,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Painter old) => old._code != _code;
}
