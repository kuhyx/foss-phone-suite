import 'dart:ui';

import 'package:flutter/foundation.dart';

/// How the camera's preview buffer has to be shown on this screen.
@immutable
class PreviewGeometry {
  const new({
    required this.buffer,
    required this.crop,
    required this.rotation,
    required this.displayRotation,
    required this.surfaceRotates,
    required this.front,
  });

  /// Size of the buffer as the camera fills it.
  final Size buffer;

  /// The part of the buffer that ends up in the picture, centred.
  final Size crop;

  /// Clockwise degrees from the buffer to the screen as it is held now.
  final int rotation;

  /// Degrees the screen is turned from the phone's natural orientation.
  final int displayRotation;

  /// Whether the texture already applies the sensor's rotation and mirroring.
  final bool surfaceRotates;

  final bool front;

  bool get _sideways => rotation % 180 != 0;

  /// Clockwise quarter turns still to apply to the texture.
  int get quarterTurns =>
      (surfaceRotates ? (360 - displayRotation) % 360 : rotation) ~/ 90;

  /// Selfies show as in a mirror.
  bool get mirror => front && !surfaceRotates;

  /// The size the texture has to be laid out at, before turning it.
  Size get textureSize =>
      surfaceRotates && (rotation + displayRotation) % 180 != 0
      ? buffer.flipped
      : buffer;

  Size get shownBuffer => _sideways ? buffer.flipped : buffer;

  double get aspectRatio {
    final shown = _sideways ? crop.flipped : crop;
    return shown.width / shown.height;
  }

  /// Turns a tap on the shown picture (0..1) into buffer coordinates (0..1).
  Offset toBuffer(Offset tap) {
    final x = front ? 1 - tap.dx : tap.dx;
    final y = tap.dy;
    final turned = switch (rotation) {
      90 => Offset(y, 1 - x),
      180 => Offset(1 - x, 1 - y),
      270 => Offset(1 - y, x),
      _ => Offset(x, y),
    };
    return Offset(
      0.5 + (turned.dx - 0.5) * crop.width / buffer.width,
      0.5 + (turned.dy - 0.5) * crop.height / buffer.height,
    );
  }
}
