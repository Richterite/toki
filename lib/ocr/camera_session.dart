import 'dart:io';
import 'dart:ui';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'ocr_frame.dart';

enum CameraStatus { off, ready, permissionDenied, unavailable }

/// Owns the camera + ML Kit recognizer and publishes throttled OCR frames.
/// Lifecycle (start on resume, stop on pause) is driven by the screen.
class CameraSession extends ChangeNotifier {
  static const throttle = Duration(milliseconds: 250);

  CameraController? controller;
  TextRecognizer? _recognizer;
  CameraStatus status = CameraStatus.off;
  OcrFrame? frame;

  /// Stream stopped and preview frozen; [frame] stays as the last live result.
  bool paused = false;

  /// User had frozen the view when the app was backgrounded: re-freeze on the
  /// first OCR frame after restart (freezing before a frame renders shows black).
  bool _freezeOnStart = false;
  double zoom = 1;
  double _minZoom = 1;
  double _maxZoom = 1;

  bool _busy = false;
  DateTime _last = DateTime.fromMillisecondsSinceEpoch(0);
  int _sensorOrientation = 0;

  // Serializes start/stop so a fast pause→resume never overlaps two controllers.
  Future<void> _op = Future.value();

  Future<void> start() => _op = _op.then((_) => _start());
  Future<void> stop() => _op = _op.then((_) => _stop());

  Future<void> pause() => _op = _op.then(
    (_) => _guard(() async {
      _freezeOnStart = false;
      final c = controller;
      if (c == null || paused) return;
      paused = true;
      if (c.value.isStreamingImages) await c.stopImageStream();
      await c.pausePreview();
    }),
  );

  Future<void> resume() => _op = _op.then(
    (_) => _guard(() async {
      _freezeOnStart = false;
      final c = controller;
      if (c == null || !paused) return;
      await c.resumePreview();
      await c.startImageStream(_onImage);
      paused = false;
    }),
  );

  /// Full-resolution photo for a sharper OCR pass while paused.
  Future<XFile?> captureStill() async {
    XFile? file;
    await (_op = _op.then(
      (_) => _guard(() async {
        final c = controller;
        if (c == null) return;
        // CameraX can't capture while the preview is unbound, so un-freeze briefly.
        if (paused) await c.resumePreview();
        file = await c.takePicture();
        if (paused) await c.pausePreview();
      }),
    ));
    return file;
  }

  /// [point] is normalized (0..1) in the upright preview.
  Future<void> focus(Offset point) async {
    final c = controller;
    if (c == null) return;
    try {
      if (c.value.focusPointSupported) await c.setFocusPoint(point);
      if (c.value.exposurePointSupported) await c.setExposurePoint(point);
    } on CameraException catch (e) {
      debugPrint('Focus failed: $e');
    }
  }

  Future<void> setZoom(double level) async {
    final c = controller;
    if (c == null) return;
    zoom = level.clamp(_minZoom, _maxZoom);
    try {
      await c.setZoomLevel(zoom);
    } on CameraException catch (e) {
      debugPrint('Zoom failed: $e');
    }
  }

  // Keeps the _op chain alive: a failed step must not skip every later start/stop.
  Future<void> _guard(Future<void> Function() body) async {
    try {
      await body();
    } catch (e) {
      debugPrint('Camera op failed: $e');
    }
    notifyListeners();
  }

  Future<void> _start() async {
    if (controller != null) return;
    try {
      final cameras = await availableCameras();
      final cam = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      _sensorOrientation = cam.sensorOrientation;
      final c = CameraController(
        cam,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: Platform.isAndroid
            ? ImageFormatGroup.nv21
            : ImageFormatGroup.bgra8888,
      );
      controller = c;
      await c.initialize();
      _minZoom = zoom = await c.getMinZoomLevel();
      _maxZoom = await c.getMaxZoomLevel();
      _recognizer = TextRecognizer(script: TextRecognitionScript.japanese);
      await c.startImageStream(_onImage);
      status = CameraStatus.ready;
    } on CameraException catch (e) {
      await _stop();
      status = e.code.startsWith('CameraAccess')
          ? CameraStatus.permissionDenied
          : CameraStatus.unavailable;
    } catch (_) {
      // No camera at all (StateError from firstWhere) or plugin missing on this platform.
      await _stop();
      status = CameraStatus.unavailable;
    }
    notifyListeners();
  }

  Future<void> _stop() async {
    final c = controller;
    final r = _recognizer;
    controller = null;
    _recognizer = null;
    frame = null;
    _freezeOnStart = paused;
    paused = false;
    if (c != null) {
      try {
        if (c.value.isStreamingImages) await c.stopImageStream();
      } catch (_) {}
      await c.dispose();
    }
    await r?.close();
    status = CameraStatus.off;
  }

  Future<void> _onImage(CameraImage image) async {
    final recognizer = _recognizer;
    final now = DateTime.now();
    if (_busy || recognizer == null || now.difference(_last) < throttle) {
      return;
    }
    _busy = true;
    _last = now;
    try {
      final input = _toInputImage(image);
      if (input == null) return;
      final text = await recognizer.processImage(input);
      // Stopped or frozen while processing: keep the frame that matches the preview.
      if (_recognizer != recognizer || paused) return;
      final words = wordsFromText(text);
      frame = OcrFrame(
        Size(image.width.toDouble(), image.height.toDouble()),
        _sensorOrientation,
        words,
      );
      notifyListeners();
      if (_freezeOnStart) pause();
    } catch (e) {
      // A dropped frame is harmless; the next one retries.
      debugPrint('OCR frame failed: $e');
    } finally {
      _busy = false;
    }
  }

  // shortcut: rotation = sensor orientation assumes the app is locked to portrait;
  // add device-orientation compensation if landscape is ever allowed.
  InputImage? _toInputImage(CameraImage image) {
    if (image.planes.length != 1) return null; // NV21 / BGRA are single-plane
    final rotation = InputImageRotationValue.fromRawValue(_sensorOrientation);
    if (rotation == null) return null;
    final plane = image.planes.first;
    return InputImage.fromBytes(
      bytes: plane.bytes,
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        // camerax reports the group as yuv420 even though the bytes are NV21.
        format: Platform.isAndroid
            ? InputImageFormat.nv21
            : InputImageFormat.bgra8888,
        bytesPerRow: plane.bytesPerRow,
      ),
    );
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}
