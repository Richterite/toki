import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Draws word boxes already mapped to screen space (see `CoordinateMapper`).
class OcrOverlayPainter extends CustomPainter {
  OcrOverlayPainter(this.boxes, this.selected, [this.missing = const {}]);

  final List<Rect> boxes;
  final Set<int> selected;

  /// Words with no dictionary entry: drawn fainter, still tappable.
  final Set<int> missing;

  static final _box = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1
    ..color = const Color(0xB3FFFFFF);
  static final _missingBox = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1
    ..color = const Color(0x4DFFFFFF);
  static final _selFill = Paint()
    ..color = Palette.accent.withValues(alpha: 0.2);
  static final _selStroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5
    ..color = Palette.accent;

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < boxes.length; i++) {
      final r = RRect.fromRectAndRadius(
        boxes[i].inflate(2),
        const Radius.circular(3),
      );
      if (selected.contains(i)) {
        canvas.drawRRect(r, _selFill);
        canvas.drawRRect(r, _selStroke);
      } else {
        canvas.drawRRect(r, missing.contains(i) ? _missingBox : _box);
      }
    }
  }

  @override
  bool shouldRepaint(OcrOverlayPainter old) =>
      !listEquals(old.boxes, boxes) ||
      !setEquals(old.selected, selected) ||
      !setEquals(old.missing, missing);
}
