import 'dart:ui';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../src/rust/api/engine.dart';
import 'furigana_filter.dart';

/// One recognized line, flattened to Unicode scalars so indices line up with
/// the char offsets Rust returns in [WordEntry].
class OcrLine {
  const OcrLine(this.text, this.charBoxes);

  final String text;

  /// One box per rune of [text], in upright image coordinates.
  final List<Rect> charBoxes;

  /// Union of [charBoxes]; the line must be non-empty.
  Rect get bounds => charBoxes.reduce((a, b) => a.expandToInclude(b));

  /// 縦書き: a multi-glyph line taller than wide.
  bool get vertical => charBoxes.length > 1 && bounds.height > bounds.width;

  /// Splits one ML Kit line into runs of Japanese elements. A non-Japanese
  /// element (Hangul, Latin) is dropped and cuts the line, so the text on either
  /// side is never glued into one token.
  static List<OcrLine> runs(List<TextElement> elements) {
    final out = <OcrLine>[];
    var runes = <int>[];
    var boxes = <Rect>[];
    void flush() {
      if (runes.isNotEmpty) {
        out.add(OcrLine(String.fromCharCodes(runes), boxes));
      }
      runes = [];
      boxes = [];
    }

    for (final el in elements) {
      if (!hasJapanese(el.text)) {
        flush();
        continue;
      }
      if (el.symbols.isNotEmpty) {
        for (final s in el.symbols) {
          for (final r in s.text.runes) {
            runes.add(r);
            boxes.add(s.boundingBox);
          }
        }
      } else {
        final elRunes = el.text.runes.toList();
        runes.addAll(elRunes);
        boxes.addAll(splitBox(el.boundingBox, elRunes.length));
      }
    }
    flush();
    return out;
  }
}

/// Splits [box] into [n] equal cells along its long axis: top→bottom for
/// 縦書き (taller than wide), left→right for 横書き.
List<Rect> splitBox(Rect box, int n) {
  if (n <= 0) return const [];
  final vertical = box.height > box.width;
  return List.generate(n, (i) {
    if (vertical) {
      final h = box.height / n;
      return Rect.fromLTWH(box.left, box.top + h * i, box.width, h);
    }
    final w = box.width / n;
    return Rect.fromLTWH(box.left + w * i, box.top, w, box.height);
  });
}

class OcrWord {
  const OcrWord(this.box, this.entry, {this.ruby});

  /// Upright image coordinates.
  final Rect box;
  final WordEntry entry;

  /// Furigana printed over this word, if any. Annotation only; never sent to Rust.
  final String? ruby;
}

/// OCR result → dictionary words: drops non-Japanese elements before the FFI
/// call and keeps furigana out of the text Rust tokenizes.
List<OcrWord> wordsFromText(RecognizedText text) {
  final lines = [
    for (final block in text.blocks)
      for (final l in block.lines) ...OcrLine.runs(l.elements),
  ];
  return [
    for (final (:line, :ruby) in splitFurigana(lines))
      ...layoutWords(line, analyzeText(text: line.text), ruby: ruby),
  ];
}

/// Unions the char boxes covered by each word and attaches the [ruby] glyphs
/// that sit along the word's span. Words not in the dictionary are kept (so a
/// tap can say so) unless they are punctuation / non-Japanese.
List<OcrWord> layoutWords(
  OcrLine line,
  List<WordEntry> words, {
  List<OcrLine> ruby = const [],
}) {
  final vertical = line.vertical;
  final out = <OcrWord>[];
  for (final w in words) {
    if (!w.found && !hasJapanese(w.surface)) continue;
    final end = w.charEnd.clamp(0, line.charBoxes.length);
    if (w.charStart >= end) continue;
    var box = line.charBoxes[w.charStart];
    for (var i = w.charStart + 1; i < end; i++) {
      box = box.expandToInclude(line.charBoxes[i]);
    }
    out.add(OcrWord(box, w, ruby: _rubyOver(box, vertical, ruby)));
  }
  return out;
}

String? _rubyOver(Rect box, bool vertical, List<OcrLine> ruby) {
  final b = StringBuffer();
  for (final r in ruby) {
    final runes = r.text.runes.toList();
    for (var i = 0; i < runes.length; i++) {
      final c = r.charBoxes[i].center;
      if (vertical
          ? c.dy >= box.top && c.dy <= box.bottom
          : c.dx >= box.left && c.dx <= box.right) {
        b.writeCharCode(runes[i]);
      }
    }
  }
  return b.isEmpty ? null : b.toString();
}

class OcrFrame {
  const OcrFrame(this.imageSize, this.rotationDegrees, this.words);

  /// Raw sensor buffer size (before rotation).
  final Size imageSize;
  final int rotationDegrees;
  final List<OcrWord> words;
}
