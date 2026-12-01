import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../ocr/coordinate_mapper.dart';
import '../ocr/ocr_frame.dart';
import '../src/rust/api/engine.dart';
import 'ocr_overlay_painter.dart';
import 'pill_button.dart';
import 'theme.dart';
import 'word_preview.dart';

/// Long-side cap for the image handed to ML Kit: keeps the PNG encode fast on
/// 12–50 MP photos while staying well above ML Kit's useful text resolution.
const kMaxScanSide = 2048.0;

/// Downscale factor (≤ 1) applied to a [region] before OCR.
double scanScale(Size region) => math.min(1, kMaxScanSide / region.longestSide);

/// Maps a box from the scaled crop that ML Kit saw back to full-image pixels.
Rect toSourceRect(Rect box, double scale, Offset origin) => Rect.fromLTRB(
  box.left / scale,
  box.top / scale,
  box.right / scale,
  box.bottom / scale,
).shift(origin);

/// OCR on one still image (gallery pick or HQ capture). Drag to select a
/// region and scan only that crop, for dense pages or manga panels.
class StillScanScreen extends StatefulWidget {
  const StillScanScreen({super.key, required this.path});

  final String path;

  @override
  State<StillScanScreen> createState() => _StillScanScreenState();
}

class _StillScanScreenState extends State<StillScanScreen> {
  final _recognizer = TextRecognizer(script: TextRecognitionScript.japanese);
  ui.Image? _image;
  List<OcrWord> _words = const [];
  List<Rect> _boxes = const [];
  WordEntry? _selected;
  CoordinateMapper? _mapper;
  Rect? _crop; // image pixels
  Offset? _dragStart;
  bool _busy = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _recognizer.close();
    _image?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      // Flutter's decoder applies EXIF orientation, so pixels are upright; the
      // crop, the re-encoded PNG and the overlay all share this one pixel space.
      final image = await decodeImageFromList(
        await File(widget.path).readAsBytes(),
      );
      if (!mounted) {
        image.dispose();
        return;
      }
      _image = image;
      await _scan();
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not open this image.');
    }
  }

  Future<void> _scan() async {
    final image = _image!;
    final bounds = Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    final crop = _crop;
    // Whole pixels inside the image: a fractional or out-of-bounds rect can make
    // toImage/ML Kit fail or never complete.
    final region = crop == null
        ? bounds
        : Rect.fromLTRB(
            crop.left.floorToDouble(),
            crop.top.floorToDouble(),
            crop.right.ceilToDouble(),
            crop.bottom.ceilToDouble(),
          ).intersect(bounds);
    if (region.width < 1 || region.height < 1) {
      setState(() {
        _crop = null;
        _error = 'Selection is empty. Drag over the text again.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _selected = null;
      _error = null;
    });
    try {
      // A hung platform call must still reach `finally`, or "Reading…" sticks.
      final scale = scanScale(region.size);
      final text = await () async {
        final file = await _writeRegion(image, region, scale);
        return _recognizer.processImage(InputImage.fromFilePath(file));
      }().timeout(const Duration(seconds: 15));
      final words = [
        for (final w in wordsFromText(text))
          OcrWord(
            toSourceRect(w.box, scale, region.topLeft),
            w.entry,
            ruby: w.ruby,
          ),
      ];
      if (!mounted) return;
      setState(() {
        if (crop != null && words.isEmpty) {
          // Keep the old words and the crop so the user can adjust it.
          _error = 'No Japanese in this selection.';
          return;
        }
        _words = words;
        _crop = null;
      });
    } catch (e) {
      debugPrint('Still OCR failed: $e');
      if (mounted) {
        setState(
          () => _error = crop == null
              ? 'Could not read this image.'
              : 'Could not read this selection.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Re-encodes [region], downscaled by [scale], as an upright PNG (no EXIF
  /// left for ML Kit to misread).
  Future<String> _writeRegion(ui.Image image, Rect region, double scale) async {
    final size = region.size * scale;
    final rec = ui.PictureRecorder();
    Canvas(rec).drawImageRect(
      image,
      region,
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.medium,
    );
    final out = await rec.endRecording().toImage(
      math.max(1, size.width.round()),
      math.max(1, size.height.round()),
    );
    final png = await out.toByteData(format: ui.ImageByteFormat.png);
    out.dispose();
    final file = File('${(await getTemporaryDirectory()).path}/still_scan.png');
    await file.writeAsBytes(png!.buffer.asUint8List(), flush: true);
    return file.path;
  }

  Offset _toImageClamped(Offset p) {
    final q = _mapper!.toImage(p);
    final img = _image!;
    return Offset(
      q.dx.clamp(0, img.width.toDouble()),
      q.dy.clamp(0, img.height.toDouble()),
    );
  }

  void _onTap(Offset p) {
    for (var i = 0; i < _boxes.length; i++) {
      if (_boxes[i].inflate(6).contains(p)) {
        setState(() => _selected = _words[i].entry);
        return;
      }
    }
    setState(() {
      _selected = null;
      _crop = null;
    });
  }

  void _onDrag(Offset p) {
    final start = _dragStart;
    if (start == null || _busy) return;
    final r = Rect.fromPoints(start, _toImageClamped(p));
    setState(() {
      _crop = r;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    return Scaffold(
      backgroundColor: Palette.background,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          if (image != null) {
            _mapper = CoordinateMapper(
              imageSize: Size(image.width.toDouble(), image.height.toDouble()),
              rotationDegrees: 0,
              widgetSize: size,
              contain: true,
            );
            _boxes = [for (final w in _words) _mapper!.toScreen(w.box)];
          }
          final selected = <int>{
            for (var i = 0; i < _words.length; i++)
              if (_selected != null &&
                  _words[i].entry.surface == _selected!.surface)
                i,
          };
          final missing = <int>{
            for (var i = 0; i < _words.length; i++)
              if (!_words[i].entry.found) i,
          };
          final crop = _crop;
          return Stack(
            fit: StackFit.expand,
            children: [
              if (image != null) RawImage(image: image, fit: BoxFit.contain),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) => _onTap(d.localPosition),
                onPanStart: image == null
                    ? null
                    : (d) => _dragStart = _toImageClamped(d.localPosition),
                onPanUpdate: (d) => _onDrag(d.localPosition),
                onPanEnd: (_) {
                  _dragStart = null;
                  // A tiny drag is a slip, not a selection.
                  final c = _crop;
                  if (c != null && c.shortestSide < 16) {
                    setState(() => _crop = null);
                  }
                },
                child: CustomPaint(
                  painter: OcrOverlayPainter(_boxes, selected, missing),
                ),
              ),
              if (crop != null && _mapper != null)
                Positioned.fromRect(
                  rect: _mapper!.toScreen(crop),
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border.all(color: Palette.accent),
                      ),
                    ),
                  ),
                ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          PillButton(
                            icon: Icons.arrow_back,
                            label: 'Camera',
                            onTap: () => Navigator.of(context).pop(),
                          ),
                          const Spacer(),
                          // Stays up while scanning so the tap visibly took.
                          if (crop != null)
                            PillButton(
                              icon: _busy ? Icons.hourglass_top : Icons.crop,
                              label: _busy ? 'Scanning…' : 'Scan selection',
                              onTap: _busy ? null : _scan,
                            ),
                        ],
                      ),
                      const Spacer(),
                      if (_selected != null)
                        WordPreview(entry: _selected!)
                      else
                        Center(child: PillButton(label: _hint())),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  String _hint() {
    if (_error != null) return _error!;
    if (_busy) return 'Reading…';
    if (_words.isEmpty) return 'No Japanese found. Drag to select an area';
    return 'Tap a word · drag to crop';
  }
}
