import 'dart:math';

import 'package:material_ui/material_ui.dart';

/// The loudness of the last seconds as bars, the newest at the right edge.
class LevelMeter extends StatelessWidget {
  const new({required this.levels, super.key});

  final List<double> levels;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: const Size(double.infinity, 48),
      painter: _LevelPainter(levels: levels, color: Theme.of(context).colorScheme.primary),
    ),
  );
}

class _LevelPainter extends CustomPainter {
  new({required this.levels, required this.color});

  static const _step = 5.0;

  final List<double> levels;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    var x = size.width - _step / 2;
    for (final level in levels.reversed) {
      if (x < 0) break;
      // A square root keeps quiet speech visible next to a shout.
      final half = max(1, sqrt(level) * size.height / 2);
      canvas.drawLine(Offset(x, size.height / 2 - half), Offset(x, size.height / 2 + half), paint);
      x -= _step;
    }
  }

  @override
  bool shouldRepaint(_LevelPainter old) => true;
}
