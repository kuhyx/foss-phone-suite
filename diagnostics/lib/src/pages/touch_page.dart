import 'package:design_system/design_system.dart';
import 'package:kuhy_diagnostics/src/check.dart';
import 'package:kuhy_diagnostics/src/device.dart';
import 'package:kuhy_diagnostics/src/pages/check_page.dart';
import 'package:kuhy_diagnostics/src/pages/full_screen.dart';
import 'package:material_ui/material_ui.dart';

/// A grid over the whole glass; every square has to feel the finger.
class TouchPage extends StatefulWidget {
  const new({required this.device, super.key});

  final Device device;

  @override
  State<TouchPage> createState() => _TouchPageState();
}

class _TouchPageState extends State<TouchPage> {
  /// About the width of a fingertip.
  static const _square = 40.0;

  final Set<(int, int)> _felt = {};

  void _touch(Offset at, Size size, int columns, int rows) {
    final square = (at.dx * columns ~/ size.width, at.dy * rows ~/ size.height);
    if (square case (final column, final row)
        when column >= 0 && row >= 0 && column < columns && row < rows && _felt.add(square)) {
      setState(() {});
      if (_felt.length == columns * rows) {
        context.leave(Result.passed('All ${columns * rows} spots answer'));
      }
    }
  }

  @override
  Widget build(BuildContext context) => FullScreen(
    device: widget.device,
    child: Scaffold(
      body: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          final columns = (size.width / _square).round();
          final rows = (size.height / _square).round();
          final left = columns * rows - _felt.length;
          void touch(PointerEvent event) => _touch(event.localPosition, size, columns, rows);
          return Listener(
            onPointerDown: touch,
            onPointerMove: touch,
            child: CustomPaint(
              size: size,
              painter: _Squares(
                Set.of(_felt),
                columns,
                rows,
                context.statusColors.success,
                Theme.of(context).dividerColor,
              ),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(Check.touch.hint!, style: Theme.of(context).textTheme.titleMedium),
                    Text('$left spots left'),
                    TextButton(
                      onPressed: () => context.leave(Result.failed('$left spots do not answer')),
                      child: const Text('The rest does not answer'),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}

class _Squares extends CustomPainter {
  const new(this.felt, this.columns, this.rows, this.feltColor, this.lineColor);

  final Set<(int, int)> felt;
  final int columns;
  final int rows;
  final Color feltColor;
  final Color lineColor;

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width / columns;
    final height = size.height / rows;
    final fill = Paint()..color = feltColor;
    final line = Paint()
      ..color = lineColor
      ..style = PaintingStyle.stroke;
    for (var column = 0; column < columns; column++) {
      for (var row = 0; row < rows; row++) {
        final square = Rect.fromLTWH(column * width, row * height, width, height);
        canvas.drawRect(square, felt.contains((column, row)) ? fill : line);
      }
    }
  }

  @override
  bool shouldRepaint(_Squares old) => old.felt.length != felt.length;
}
