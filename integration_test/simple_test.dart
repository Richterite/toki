import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:kanji_ocr/main.dart';
import 'package:kanji_ocr/src/rust/api/engine.dart';
import 'package:kanji_ocr/src/rust/api/user.dart';
import 'package:kanji_ocr/src/rust/frb_generated.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await RustLib.init();
    await bootstrapEngine();
  });

  test('deconjugates and looks up via Rust engine', () {
    final r = analyzeText(text: '食べている');
    expect(r, hasLength(1));
    expect(r.first.lemma, '食べる');
    expect(r.first.reading, 'たべる');
    expect(r.first.found, isTrue);
  });

  test('kanji breakdown from kanjidic', () {
    final k = lookupKanji(text: '日本語を');
    expect(k.map((e) => e.kanji), ['日', '本', '語']);
    expect(k.first.strokes, 4);
  });

  test('history round-trips through user_data.db', () {
    const w = SavedWord(
      kanji: '雨',
      reading: 'あめ',
      meanings: ['rain'],
      pos: ['n'],
    );
    addHistory(word: w);
    expect(listHistory().first.kanji, '雨');
    setBookmark(word: w, bookmarked: true);
    expect(bookmarksCsv(), contains('雨,あめ,rain'));
    setBookmark(word: w, bookmarked: false);
  });
}
