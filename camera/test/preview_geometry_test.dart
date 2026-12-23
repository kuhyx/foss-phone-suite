import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:suite_camera/core/preview_geometry.dart';

PreviewGeometry geometry({
  int rotation = 90,
  int display = 0,
  bool rotates = false,
  bool front = false,
  Size crop = const Size(400, 300),
}) => PreviewGeometry(
  buffer: const Size(400, 300),
  crop: crop,
  rotation: rotation,
  displayRotation: display,
  surfaceRotates: rotates,
  front: front,
);

void main() {
  test('a portrait phone shows a sideways sensor turned and upright', () {
    final g = geometry();
    expect(g.quarterTurns, 1);
    expect(g.aspectRatio, 0.75);
    expect(g.shownBuffer, const Size(300, 400));
    expect(g.textureSize, const Size(400, 300));
    expect(g.mirror, isFalse);
  });

  test('a square crop is square', () {
    expect(geometry(crop: const Size(300, 300)).aspectRatio, 1);
  });

  test('a surface that rotates itself only undoes the display turn', () {
    expect(geometry(rotates: true).quarterTurns, 0);
    expect(geometry(rotates: true).textureSize, const Size(300, 400));
    final landscape = geometry(rotates: true, display: 90, rotation: 0);
    expect(landscape.quarterTurns, 3);
    expect(landscape.textureSize, const Size(300, 400));
    expect(geometry(rotates: true, front: true).mirror, isFalse);
  });

  test('taps map back into the buffer for every rotation', () {
    const tap = Offset(0.25, 0.1);
    Offset map(int rotation) => geometry(rotation: rotation).toBuffer(tap);
    expect(map(0), within<Offset>(distance: 1e-9, from: tap));
    expect(
      map(90),
      within<Offset>(distance: 1e-9, from: const Offset(0.1, 0.75)),
    );
    expect(
      map(180),
      within<Offset>(distance: 1e-9, from: const Offset(0.75, 0.9)),
    );
    expect(
      map(270),
      within<Offset>(distance: 1e-9, from: const Offset(0.9, 0.25)),
    );
  });

  test('a mirrored front preview and a crop are undone', () {
    final g = geometry(rotation: 0, front: true, crop: const Size(300, 300));
    expect(g.mirror, isTrue);
    final point = g.toBuffer(Offset.zero);
    expect(point.dx, closeTo(0.875, 1e-9));
    expect(point.dy, 0);
  });
}
