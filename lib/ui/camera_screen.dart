import 'package:camera/camera.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../ocr/camera_session.dart';
import '../ocr/coordinate_mapper.dart';
import '../ocr/ocr_frame.dart';
import '../src/rust/api/engine.dart';
import 'focus_box_overlay.dart';
import 'lookup_test_screen.dart';
import 'ocr_overlay_painter.dart';
import 'pill_button.dart';
import 'saved_words_screen.dart';
import 'still_scan_screen.dart';
import 'theme.dart';
import 'word_preview.dart';

/// Live OCR: edge-to-edge viewfinder, word boxes, tap a word to preview it.
class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen>
    with WidgetsBindingObserver {
  final _session = CameraSession();
  WordEntry? _selected;
  List<OcrWord> _words = const [];
  List<Rect> _boxes = const [];
  CoordinateMapper? _previewMapper;
  Offset? _focusAt;
  int _focusTick = 0;
  double _zoomBase = 1;

  /// Focus mode: only words inside [_focusBox] (screen coords) are shown, and the
  /// one nearest its crosshair is looked up live into [_live].
  bool _focusMode = false;

  /// Moved by the overlay itself during a drag (no rebuild here); words are
  /// re-filtered on the next OCR frame and once when the finger lifts.
  ValueNotifier<Rect>? _focusBox;
  WordEntry? _live;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _session.addListener(_onSession);
    _session.start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _session.removeListener(_onSession);
    _session.dispose();
    _focusBox?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      // Not `inactive`: screenshots and the notification shade fire it, and
      // re-initializing the camera there leaves a black preview.
      case AppLifecycleState.paused:
        _session.stop();
      case AppLifecycleState.resumed:
        _session.start();
      default:
    }
  }

  void _onSession() => setState(() {});

  void _openManual() => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => const LookupTestScreen()));

  Future<void> _openStill(String path) async {
    await _session.pause(); // no live OCR behind the still screen
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => StillScanScreen(path: path)),
    );
  }

  Future<void> _openSaved() async {
    await _session.pause();
    if (!mounted) return;
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const SavedWordsScreen()));
  }

  Future<void> _openGallery() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file != null && mounted) await _openStill(file.path);
  }

  Future<void> _scanHq() async {
    final file = await _session.captureStill();
    if (file != null && mounted) await _openStill(file.path);
  }

  void _togglePause() {
    // Pausing in focus mode keeps the live pick on screen.
    setState(() => _selected = _session.paused ? null : _live);
    _session.paused ? _session.resume() : _session.pause();
  }

  void _onTap(Offset p) {
    for (var i = 0; i < _boxes.length; i++) {
      if (_boxes[i].inflate(6).contains(p)) {
        setState(() => _selected = _words[i].entry);
        _session.pause(); // freeze so the box stays under the finger
        return;
      }
    }
    setState(() => _selected = null);
    if (_session.paused) {
      _session.resume();
      return;
    }
    _focusCamera(p);
  }

  /// Tap-to-focus / exposure at screen point [p], with a fading ring.
  void _focusCamera(Offset p) {
    final m = _previewMapper;
    if (m == null) return;
    final q = m.toImage(p);
    _session.focus(
      Offset(
        (q.dx / m.uprightSize.width).clamp(0, 1),
        (q.dy / m.uprightSize.height).clamp(0, 1),
      ),
    );
    setState(() {
      _focusAt = p;
      _focusTick++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = _session.controller;
    return Scaffold(
      backgroundColor: Palette.primary,
      body: switch (_session.status) {
        CameraStatus.permissionDenied => _Fallback(
          message:
              'Camera access is off. Allow it in Settings to read text live, '
              'or type the text instead.',
          onRetry: _session.start,
          onManual: _openManual,
        ),
        CameraStatus.unavailable => _Fallback(
          message: 'No usable camera on this device.',
          onManual: _openManual,
        ),
        _ when controller == null || !controller.value.isInitialized =>
          const SizedBox.expand(),
        _ => _viewfinder(controller),
      },
    );
  }

  Widget _viewfinder(CameraController controller) {
    final preview = controller.value.previewSize!; // landscape (w > h)
    final frame = _session.frame;
    final paused = _session.paused;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        // Same geometry as the FittedBox below; used to place focus points.
        _previewMapper = CoordinateMapper(
          imageSize: Size(preview.height, preview.width),
          rotationDegrees: 0,
          widgetSize: size,
        );
        final focusBox = _focusMode
            ? (_focusBox ??= ValueNotifier(
                Rect.fromCenter(
                  center: size.center(Offset.zero),
                  width: size.width * 0.8,
                  height: 120,
                ),
              )).value
            : null;
        _words = frame?.words ?? const [];
        if (frame == null) {
          _boxes = const [];
        } else {
          final mapper = CoordinateMapper(
            imageSize: frame.imageSize,
            rotationDegrees: frame.rotationDegrees,
            widgetSize: size,
          );
          _boxes = [for (final w in _words) mapper.toScreen(w.box)];
          if (focusBox != null) {
            // Everything downstream (painter, taps) sees only in-box words.
            final keep = [
              for (var i = 0; i < _boxes.length; i++)
                if (focusBox.contains(_boxes[i].center)) i,
            ];
            _words = [for (final i in keep) _words[i]];
            _boxes = [for (final i in keep) _boxes[i]];
          }
        }
        final pick = focusBox != null && !paused
            ? pickFocusWord(_boxes, focusBox)
            : null;
        _live = pick == null ? null : _words[pick].entry;
        final shown = _selected ?? _live;
        final selected = <int>{
          for (var i = 0; i < _words.length; i++)
            if (shown != null && _words[i].entry.surface == shown.surface) i,
        };
        final missing = <int>{
          for (var i = 0; i < _words.length; i++)
            if (!_words[i].entry.found) i,
        };
        return Stack(
          fit: StackFit.expand,
          children: [
            // shortcut: assumes preview and stream share one aspect ratio (true for
            // the same ResolutionPreset); map with previewSize if they ever diverge.
            ClipRect(
              child: FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: preview.height,
                  height: preview.width,
                  child: CameraPreview(controller),
                ),
              ),
            ),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) => _onTap(d.localPosition),
              onScaleStart: (_) => _zoomBase = _session.zoom,
              onScaleUpdate: (d) {
                if (d.pointerCount >= 2) _session.setZoom(_zoomBase * d.scale);
              },
              child: CustomPaint(
                painter: OcrOverlayPainter(_boxes, selected, missing),
              ),
            ),
            if (focusBox != null)
              // Frozen with the frame while paused; taps then reach the words.
              IgnorePointer(
                ignoring: paused,
                child: FocusBoxOverlay(
                  box: _focusBox!,
                  area: size,
                  onSettled: () {
                    setState(() {}); // re-filter words for the new box
                    _focusCamera(_focusBox!.value.center);
                  },
                  onTapUp: _onTap,
                ),
              ),
            if (_focusAt case final p?)
              Positioned(
                left: p.dx - 24,
                top: p.dy - 24,
                child: IgnorePointer(
                  child: TweenAnimationBuilder<double>(
                    key: ValueKey(_focusTick),
                    tween: Tween(begin: 1, end: 0),
                    duration: const Duration(milliseconds: 800),
                    builder: (_, o, child) => Opacity(opacity: o, child: child),
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: Palette.accent),
                      ),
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
                          icon: paused ? Icons.play_arrow : Icons.pause,
                          label: paused ? 'Resume' : 'Pause',
                          onTap: _togglePause,
                        ),
                        const SizedBox(width: 8),
                        PillButton(
                          icon: Icons.crop_free,
                          label: 'Focus',
                          active: _focusMode,
                          onTap: () => setState(() {
                            _focusMode = !_focusMode;
                            _selected = null;
                          }),
                        ),
                        const Spacer(),
                        PillButton(
                          icon: Icons.photo_outlined,
                          label: 'Photo',
                          compact: true,
                          onTap: _openGallery,
                        ),
                        const SizedBox(width: 8),
                        PillButton(
                          icon: Icons.keyboard_outlined,
                          label: 'Type',
                          compact: true,
                          onTap: _openManual,
                        ),
                        const SizedBox(width: 8),
                        PillButton(
                          icon: Icons.bookmark_border,
                          label: 'History & bookmarks',
                          compact: true,
                          onTap: _openSaved,
                        ),
                      ],
                    ),
                    const Spacer(),
                    if (shown != null)
                      WordPreview(entry: shown)
                    else if (paused)
                      Center(
                        child: PillButton(
                          icon: Icons.center_focus_strong_outlined,
                          label: 'Scan sharper',
                          onTap: _scanHq,
                        ),
                      )
                    else
                      Center(
                        child: PillButton(
                          label: _words.isEmpty
                              ? (focusBox != null
                                    ? 'Move the box over a word'
                                    : 'Point at Japanese text')
                              : 'Tap a word',
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Fallback extends StatelessWidget {
  const _Fallback({
    required this.message,
    required this.onManual,
    this.onRetry,
  });

  final String message;
  final VoidCallback onManual;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Palette.background,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('カメラ', style: PaletteText.headword),
              const SizedBox(height: 8),
              Text(message, style: PaletteText.definition),
              const SizedBox(height: 24),
              Wrap(
                spacing: 8,
                children: [
                  if (onRetry != null)
                    PillButton(
                      icon: Icons.refresh,
                      label: 'Try again',
                      onTap: onRetry,
                    ),
                  PillButton(
                    icon: Icons.keyboard_outlined,
                    label: 'Type instead',
                    onTap: onManual,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
