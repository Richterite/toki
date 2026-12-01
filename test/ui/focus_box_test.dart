import 'package:material_ui/material_ui.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:kanji_ocr/ui/focus_box_overlay.dart';
import 'package:kanji_ocr/ui/still_scan_screen.dart';
import 'package:kanji_ocr/ui/word_detail_sheet.dart';

void main() {
  const focus = Rect.fromLTWH(100, 100, 200, 100); // center (200, 150)
  const area = Size(400, 800);

  group('pickFocusWord', () {
    test('picks the in-box word nearest the crosshair', () {
      final boxes = [
        const Rect.fromLTWH(110, 110, 40, 40), // inside, far
        const Rect.fromLTWH(185, 135, 40, 40), // inside, near center
        const Rect.fromLTWH(190, 10, 20, 20), // outside, above
      ];
      expect(pickFocusWord(boxes, focus), 1);
    });

    test('ignores words outside and returns null when none fit', () {
      expect(pickFocusWord([const Rect.fromLTWH(0, 0, 20, 20)], focus), isNull);
      expect(pickFocusWord(const [], focus), isNull);
    });
  });

  test('moveBox stays inside the area', () {
    expect(
      moveBox(focus, const Offset(-500, 900), area).topLeft,
      const Offset(0, 700),
    );
  });

  test('resizeBox keeps the opposite corner and the minimum size', () {
    final r = resizeBox(focus, Alignment.topLeft, const Offset(500, 500), area);
    expect(r.bottomRight, focus.bottomRight);
    expect(r.size, kFocusMinSize);
  });

  test('scaled crop boxes map back to full-image pixels', () {
    const region = Rect.fromLTWH(500, 300, 4096, 1024);
    final scale = scanScale(region.size);
    expect(scale, 0.5);
    expect(
      toSourceRect(const Rect.fromLTWH(10, 20, 30, 40), scale, region.topLeft),
      const Rect.fromLTWH(520, 340, 60, 80),
    );
    expect(scanScale(const Size(800, 600)), 1);
  });

  test('posLabel translates JMdict codes and falls back to the raw code', () {
    expect(posLabel('v5u'), 'Godan verb');
    expect(posLabel('v5k-s'), 'Godan verb');
    expect(posLabel('v1'), 'Ichidan verb');
    expect(posLabel('adj-na'), 'na-Adjective');
    expect(posLabel('xyz'), 'xyz');
  });

  testWidgets('a drag moves the box 1:1 with no slop', (tester) async {
    final box = ValueNotifier(const Rect.fromLTWH(100, 100, 200, 100));
    var settled = 0;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: FocusBoxOverlay(
          box: box,
          area: const Size(800, 600),
          onSettled: () => settled++,
        ),
      ),
    );
    final g = await tester.startGesture(const Offset(200, 150));
    // Two moves before any frame: both must count.
    await g.moveBy(const Offset(3, 0));
    await g.moveBy(const Offset(4, 2));
    expect(box.value.topLeft, const Offset(107, 102));
    await g.moveBy(const Offset(20, 0));
    await g.up();
    expect(settled, 1);
    await tester.pump(); // hit zones follow the box on the next frame

    // Corner target is 44px: grab 20px outside the bottom-right corner.
    final r = box.value;
    final c = await tester.startGesture(r.bottomRight + const Offset(20, 20));
    await c.moveBy(const Offset(30, 10));
    await c.up();
    expect(box.value.topLeft, r.topLeft);
    expect(box.value.bottomRight, r.bottomRight + const Offset(30, 10));
  });
}
