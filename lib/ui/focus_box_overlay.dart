import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

const kFocusMinSize = Size(64, 40);
const _handle = 44.0; // corner touch target (visual mark stays 14px)

/// Index of the box whose center is inside [focus] and nearest its center
/// (the crosshair), or null when none is inside.
int? pickFocusWord(List<Rect> boxes, Rect focus) {
  int? best;
  var bestDist = double.infinity;
  for (var i = 0; i < boxes.length; i++) {
    final c = boxes[i].center;
    if (!focus.contains(c)) continue;
    final d = (c - focus.center).distanceSquared;
    if (d < bestDist) {
      best = i;
      bestDist = d;
    }
  }
  return best;
}

/// [box] moved by [delta], kept inside [area].
Rect moveBox(Rect box, Offset delta, Size area) => Rect.fromLTWH(
  (box.left + delta.dx).clamp(0, (area.width - box.width).clamp(0, area.width)),
  (box.top + delta.dy).clamp(
    0,
    (area.height - box.height).clamp(0, area.height),
  ),
  box.width,
  box.height,
);

/// [box] with its [corner] dragged by [delta]; the opposite corner stays put.
Rect resizeBox(Rect box, Alignment corner, Offset delta, Size area) {
  var Rect(:left, :top, :right, :bottom) = box;
  if (corner.x < 0) {
    left = (left + delta.dx).clamp(0, right - kFocusMinSize.width);
  } else {
    right = (right + delta.dx).clamp(left + kFocusMinSize.width, area.width);
  }
  if (corner.y < 0) {
    top = (top + delta.dy).clamp(0, bottom - kFocusMinSize.height);
  } else {
    bottom = (bottom + delta.dy).clamp(top + kFocusMinSize.height, area.height);
  }
  return Rect.fromLTRB(left, top, right, bottom);
}

/// Pleco-style focus box over the viewfinder: drag inside to move, drag a
/// corner to resize. [box] is updated directly on every pointer move, so the
/// drag repaints only this overlay; nothing above it rebuilds. [onSettled]
/// fires when the finger lifts.
///
/// Raw [Listener]s, not gesture recognizers: no touch slop and no arena, so the
/// box follows the finger 1:1 from the first pixel.
class FocusBoxOverlay extends StatefulWidget {
  const FocusBoxOverlay({
    super.key,
    required this.box,
    required this.area,
    this.onSettled,
    this.onTapUp,
  });

  final ValueNotifier<Rect> box;
  final Size area;
  final VoidCallback? onSettled;

  /// A tap (no real drag) inside the box, in the overlay's (= viewfinder's)
  /// coordinates.
  final ValueChanged<Offset>? onTapUp;

  @override
  State<FocusBoxOverlay> createState() => _FocusBoxOverlayState();
}

class _FocusBoxOverlayState extends State<FocusBoxOverlay> {
  int? _pointer; // the one finger driving the box; others are ignored
  double _travel = 0;

  Widget _zone(Rect rect, Rect Function(Rect box, Offset delta) apply) {
    return Positioned.fromRect(
      rect: rect,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) {
          if (_pointer != null) return;
          _pointer = e.pointer;
          _travel = 0;
        },
        onPointerMove: (e) {
          if (e.pointer != _pointer) return;
          _travel += e.delta.distance;
          // Read the live value: several moves can arrive within one frame.
          widget.box.value = apply(widget.box.value, e.delta);
        },
        onPointerUp: (e) {
          if (e.pointer != _pointer) return;
          _pointer = null;
          if (_travel < kTouchSlop) {
            final me = context.findRenderObject() as RenderBox?;
            if (me != null) widget.onTapUp?.call(me.globalToLocal(e.position));
          } else {
            widget.onSettled?.call();
          }
        },
        onPointerCancel: (e) {
          if (e.pointer != _pointer) return;
          _pointer = null;
          widget.onSettled?.call();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final area = widget.area;
    return RepaintBoundary(
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(painter: _FocusPainter(widget.box)),
            ),
          ),
          // Only these hit zones move with the box; rebuilding them is cheap.
          ValueListenableBuilder<Rect>(
            valueListenable: widget.box,
            builder: (context, box, _) => Stack(
              children: [
                _zone(box, (b, d) => moveBox(b, d, area)),
                for (final corner in const [
                  Alignment.topLeft,
                  Alignment.topRight,
                  Alignment.bottomLeft,
                  Alignment.bottomRight,
                ])
                  _zone(
                    Rect.fromCenter(
                      center: corner.withinRect(box),
                      width: _handle,
                      height: _handle,
                    ),
                    (b, d) => resizeBox(b, corner, d, area),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FocusPainter extends CustomPainter {
  _FocusPainter(this.notifier) : super(repaint: notifier);

  final ValueNotifier<Rect> notifier;

  @override
  void paint(Canvas canvas, Size size) {
    final box = notifier.value;
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & size)
        ..addRect(box),
      Paint()..color = Palette.scrim,
    );
    final ink = Paint()
      ..color = Palette.accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawRect(box, ink);

    // Corner handles: short thick L marks.
    final handle = Paint()
      ..color = Palette.accent
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    const len = 14.0;
    for (final (p, sx, sy) in [
      (box.topLeft, 1.0, 1.0),
      (box.topRight, -1.0, 1.0),
      (box.bottomLeft, 1.0, -1.0),
      (box.bottomRight, -1.0, -1.0),
    ]) {
      canvas
        ..drawLine(p, p.translate(sx * len, 0), handle)
        ..drawLine(p, p.translate(0, sy * len), handle);
    }

    final c = box.center;
    final hair = Paint()
      ..color = Palette.accent.withValues(alpha: 0.8)
      ..strokeWidth = 1;
    canvas
      ..drawLine(c.translate(-7, 0), c.translate(7, 0), hair)
      ..drawLine(c.translate(0, -7), c.translate(0, 7), hair);
  }

  @override
  bool shouldRepaint(_FocusPainter old) => old.notifier != notifier;
}
