import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:kanji_ocr/ocr/ocr_frame.dart';
import 'package:kanji_ocr/src/rust/api/engine.dart';

WordEntry _w(int start, int end, {bool found = true}) => WordEntry(
  surface: 's',
  lemma: 'l',
  kanji: 'k',
  reading: 'r',
  meanings: const [],
  pos: const [],
  charStart: start,
  charEnd: end,
  found: found,
);

void main() {
  test('splitBox: horizontal splits left→right', () {
    expect(splitBox(const Rect.fromLTWH(0, 0, 30, 10), 3), const [
      Rect.fromLTWH(0, 0, 10, 10),
      Rect.fromLTWH(10, 0, 10, 10),
      Rect.fromLTWH(20, 0, 10, 10),
    ]);
  });

  test('splitBox: vertical (縦書き) splits top→bottom', () {
    expect(splitBox(const Rect.fromLTWH(0, 0, 10, 20), 2), const [
      Rect.fromLTWH(0, 0, 10, 10),
      Rect.fromLTWH(0, 10, 10, 10),
    ]);
  });

  test('layoutWords unions char boxes per word, skips not-found', () {
    // 日本語を読む laid out vertically, one 10x10 cell per char.
    final line = OcrLine(
      '日本語を読む',
      splitBox(const Rect.fromLTWH(0, 0, 10, 60), 6),
    );
    final words = layoutWords(line, [
      _w(0, 3),
      _w(3, 4, found: false),
      _w(4, 6),
    ]);
    expect(words.map((w) => w.box), const [
      Rect.fromLTWH(0, 0, 10, 30),
      Rect.fromLTWH(0, 40, 10, 20),
    ]);
  });

  test('layoutWords ignores out-of-range offsets instead of throwing', () {
    final line = OcrLine('ab', splitBox(const Rect.fromLTWH(0, 0, 20, 10), 2));
    expect(
      layoutWords(line, [_w(1, 9)]).single.box,
      const Rect.fromLTWH(10, 0, 10, 10),
    );
    expect(layoutWords(line, [_w(5, 9)]), isEmpty);
  });
}
