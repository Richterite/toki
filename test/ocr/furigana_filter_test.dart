import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:kanji_ocr/ocr/furigana_filter.dart';
import 'package:kanji_ocr/ocr/ocr_frame.dart';
import 'package:kanji_ocr/src/rust/api/engine.dart';

OcrLine _line(String text, Rect box) =>
    OcrLine(text, splitBox(box, text.runes.length));

void main() {
  test('hasJapanese rejects Latin / Hangul, accepts kana and kanji', () {
    expect(hasJapanese('HELLO 2024'), isFalse);
    expect(hasJapanese('안녕하세요'), isFalse);
    expect(hasJapanese('ひらがな'), isTrue);
    expect(hasJapanese('カタカナ'), isTrue);
    expect(hasJapanese('漢'), isTrue);
  });

  test('横書き: small kana above kanji becomes ruby of that line', () {
    final main = _line('漢字', const Rect.fromLTWH(0, 100, 80, 40));
    final ruby = _line('かんじ', const Rect.fromLTWH(5, 84, 70, 12));
    final out = splitFurigana([ruby, main]);
    expect(out.single.line, same(main));
    expect(out.single.ruby, [ruby]);
  });

  test('縦書き: small kana right of a kanji column becomes ruby', () {
    final main = _line('漢字', const Rect.fromLTWH(100, 0, 40, 80));
    final ruby = _line('かんじ', const Rect.fromLTWH(143, 5, 12, 70));
    final out = splitFurigana([main, ruby]);
    expect(out.single.line, same(main));
    expect(out.single.ruby, [ruby]);
  });

  test('kana at >= 58% of the kanji size stays primary text', () {
    final main = _line('漢字', const Rect.fromLTWH(0, 100, 80, 40));
    final kana = _line('かんじ', const Rect.fromLTWH(0, 70, 90, 24)); // 0.6
    expect(splitFurigana([kana, main]).map((e) => e.line), [kana, main]);
  });

  test('kana at ~50% of the kanji size is now furigana', () {
    final main = _line('漢字', const Rect.fromLTWH(0, 100, 80, 40));
    final ruby = _line('かんじ', const Rect.fromLTWH(5, 78, 70, 20)); // 0.5
    expect(splitFurigana([ruby, main]).single.ruby, [ruby]);
  });

  test('small kana far from any kanji line stays primary text', () {
    final main = _line('漢字', const Rect.fromLTWH(0, 100, 80, 40));
    final kana = _line('かな', const Rect.fromLTWH(0, 0, 24, 12));
    expect(splitFurigana([kana, main]), hasLength(2));
  });

  test('layoutWords attaches ruby glyphs over each word span', () {
    final main = _line('日本語', const Rect.fromLTWH(0, 100, 120, 40));
    final ruby = _line('にほんご', const Rect.fromLTWH(0, 86, 120, 12));
    WordEntry w(int s, int e) => WordEntry(
      surface: 's',
      lemma: 'l',
      kanji: 'k',
      reading: 'r',
      meanings: const [],
      pos: const [],
      charStart: s,
      charEnd: e,
      found: true,
    );
    final words = layoutWords(main, [w(0, 2), w(2, 3)], ruby: [ruby]);
    expect(words.map((w) => w.ruby), ['にほん', 'ご']);
  });

  WordEntry entry(String surface, int s, int e, {bool found = true}) =>
      WordEntry(
        surface: surface,
        lemma: surface,
        kanji: '',
        reading: '',
        meanings: const [],
        pos: const [],
        charStart: s,
        charEnd: e,
        found: found,
      );

  test('layoutWords keeps unfound Japanese words, drops punctuation', () {
    final line = _line('朝向、', const Rect.fromLTWH(0, 0, 90, 30));
    final words = layoutWords(line, [
      entry('朝', 0, 1),
      entry('向', 1, 2, found: false),
      entry('、', 2, 3, found: false),
    ]);
    expect(words.map((w) => w.entry.surface), ['朝', '向']);
  });

  test('non-Japanese elements are dropped and split the line', () {
    TextElement el(String text, double x) => TextElement(
      text: text,
      symbols: const [],
      boundingBox: Rect.fromLTWH(x, 0, 30.0 * text.runes.length, 30),
      recognizedLanguages: const [],
      cornerPoints: const [],
      confidence: null,
      angle: null,
    );
    final runs = OcrLine.runs([
      el('朝向、', 0),
      el('향하다', 90),
      el('前往', 180),
      el('HELLO', 240),
    ]);
    expect(runs.map((l) => l.text), ['朝向、', '前往']);
    expect(runs.last.charBoxes.first.left, 180);
  });
}
