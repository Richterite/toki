import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:kanji_ocr/ocr/coordinate_mapper.dart';

void main() {
  test('rotation 0, same aspect: plain scale', () {
    final m = CoordinateMapper(
      imageSize: const Size(100, 200),
      rotationDegrees: 0,
      widgetSize: const Size(200, 400),
    );
    expect(
      m.toScreen(const Rect.fromLTRB(10, 20, 30, 40)),
      const Rect.fromLTRB(20, 40, 60, 80),
    );
  });

  test(
    'rotation 90 swaps the image axes (1280x720 sensor -> 720x1280 upright)',
    () {
      final m = CoordinateMapper(
        imageSize: const Size(1280, 720),
        rotationDegrees: 90,
        widgetSize: const Size(360, 640),
      );
      expect(m.uprightSize, const Size(720, 1280));
      expect(
        m.toScreen(const Rect.fromLTRB(0, 0, 720, 1280)),
        const Rect.fromLTRB(0, 0, 360, 640),
      );
    },
  );

  test('rotation 270 also swaps; 180 does not', () {
    Size up(int deg) => CoordinateMapper(
      imageSize: const Size(1280, 720),
      rotationDegrees: deg,
      widgetSize: const Size(1, 1),
    ).uprightSize;
    expect(up(270), const Size(720, 1280));
    expect(up(180), const Size(1280, 720));
  });

  test('cover crops the overflowing axis symmetrically', () {
    // 720x1280 upright into a 400x400 widget: scale = 400/720, height overflows.
    final m = CoordinateMapper(
      imageSize: const Size(1280, 720),
      rotationDegrees: 90,
      widgetSize: const Size(400, 400),
    );
    const s = 400 / 720;
    final dy = (400 - 1280 * s) / 2;
    final r = m.toScreen(const Rect.fromLTRB(0, 640, 720, 640));
    expect(r.left, 0);
    expect(r.right, closeTo(400, 1e-9));
    expect(r.top, closeTo(640 * s + dy, 1e-9));
    expect(r.top, closeTo(200, 1e-9)); // image center lands on widget center
  });

  test('mirror flips horizontally and keeps left <= right', () {
    final m = CoordinateMapper(
      imageSize: const Size(100, 100),
      rotationDegrees: 0,
      widgetSize: const Size(100, 100),
      mirror: true,
    );
    expect(
      m.toScreen(const Rect.fromLTRB(10, 0, 30, 10)),
      const Rect.fromLTRB(70, 0, 90, 10),
    );
  });

  test('contain letterboxes and toImage inverts toScreen', () {
    // 400x200 image in a 200x200 widget: scale 0.5, 50px bars top and bottom.
    for (final mirror in [false, true]) {
      final m = CoordinateMapper(
        imageSize: const Size(400, 200),
        rotationDegrees: 0,
        widgetSize: const Size(200, 200),
        mirror: mirror,
        contain: true,
      );
      final r = m.toScreen(const Rect.fromLTRB(0, 0, 400, 200));
      expect(r, const Rect.fromLTRB(0, 50, 200, 150));
      const p = Offset(123, 45);
      final back = m.toImage(
        m.toScreen(Rect.fromCenter(center: p, width: 0, height: 0)).center,
      );
      expect(back.dx, closeTo(p.dx, 1e-9));
      expect(back.dy, closeTo(p.dy, 1e-9));
    }
  });
}
