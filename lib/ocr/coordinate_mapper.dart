import 'dart:math' as math;
import 'dart:ui';

/// Maps ML Kit bounding boxes onto a widget that shows the image centered with
/// `BoxFit.cover` (camera, cropped) or `BoxFit.contain` (still image, letterboxed).
///
/// ML Kit reports boxes in the *upright* image space, i.e. after applying
/// [rotationDegrees]; for 90/270 that space has width and height swapped
/// relative to the raw sensor buffer [imageSize].
class CoordinateMapper {
  CoordinateMapper({
    required Size imageSize,
    required int rotationDegrees,
    required this.widgetSize,
    this.mirror = false,
    bool contain = false,
  }) : uprightSize = rotationDegrees % 180 == 90
           ? Size(imageSize.height, imageSize.width)
           : imageSize {
    _scale = (contain ? math.min : math.max)(
      widgetSize.width / uprightSize.width,
      widgetSize.height / uprightSize.height,
    );
    _dx = (widgetSize.width - uprightSize.width * _scale) / 2;
    _dy = (widgetSize.height - uprightSize.height * _scale) / 2;
  }

  final Size uprightSize;
  final Size widgetSize;

  /// Front camera previews are mirrored horizontally.
  final bool mirror;

  late final double _scale;
  late final double _dx;
  late final double _dy;

  Rect toScreen(Rect r) {
    final left = r.left * _scale + _dx;
    final right = r.right * _scale + _dx;
    return Rect.fromLTRB(
      mirror ? widgetSize.width - right : left,
      r.top * _scale + _dy,
      mirror ? widgetSize.width - left : right,
      r.bottom * _scale + _dy,
    );
  }

  /// Inverse of [toScreen] for a point: widget → upright image coordinates.
  Offset toImage(Offset p) {
    final x = mirror ? widgetSize.width - p.dx : p.dx;
    return Offset((x - _dx) / _scale, (p.dy - _dy) / _scale);
  }
}
