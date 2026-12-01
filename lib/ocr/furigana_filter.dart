import 'ocr_frame.dart';

/// Ruby smaller than this fraction of the host kanji line's glyph size is furigana.
const kFuriganaRatio = 0.58;

final _japanese = RegExp(
  r'[\u3040-\u30FF\u3400-\u4DBF\u4E00-\u9FFF\uF900-\uFAFF\u3005\u3006]',
);
final _kanji = RegExp(r'[\u3400-\u4DBF\u4E00-\u9FFF\uF900-\uFAFF\u3005]');
final _kanaOnly = RegExp(r'^[\u3040-\u30FF]+$');

/// False for Latin / Hangul / digits-only text; such ML Kit elements never reach Rust.
bool hasJapanese(String s) => _japanese.hasMatch(s);

/// Splits recognized lines into primary text and furigana. A kana-only line is
/// furigana when its glyph size is < [kFuriganaRatio] of a kanji line it sits
/// beside: above it for 横書き, to its right for 縦書き. Furigana lines are
/// returned attached to their host line instead of as primary text.
// shortcut: works on whole ML Kit lines; furigana merged into the same line as
// its kanji is not separated. Split per element if devices show that.
List<({OcrLine line, List<OcrLine> ruby})> splitFurigana(List<OcrLine> lines) {
  final hosts = <int, List<OcrLine>>{};
  final isRuby = List.filled(lines.length, false);
  for (var i = 0; i < lines.length; i++) {
    final r = lines[i];
    if (!_kanaOnly.hasMatch(r.text)) continue;
    final rb = r.bounds;
    int? best;
    var bestGap = double.infinity;
    for (var j = 0; j < lines.length; j++) {
      final m = lines[j];
      if (j == i || !_kanji.hasMatch(m.text)) continue;
      final mb = m.bounds;
      // A one-glyph host has no orientation of its own; try both.
      for (final v
          in m.charBoxes.length > 1 ? [m.vertical] : const [false, true]) {
        final mainSize = v ? mb.width : mb.height;
        final rubySize = v ? rb.width : rb.height;
        if (rubySize >= kFuriganaRatio * mainSize) continue;
        final gap = v ? rb.left - mb.right : mb.top - rb.bottom;
        final overlaps = v
            ? rb.top < mb.bottom && rb.bottom > mb.top
            : rb.left < mb.right && rb.right > mb.left;
        if (!overlaps || gap < -mainSize / 2 || gap > mainSize) continue;
        if (gap < bestGap) {
          best = j;
          bestGap = gap;
        }
      }
    }
    if (best != null) {
      isRuby[i] = true;
      hosts.putIfAbsent(best, () => []).add(r);
    }
  }
  return [
    for (var i = 0; i < lines.length; i++)
      if (!isRuby[i]) (line: lines[i], ruby: hosts[i] ?? const []),
  ];
}
