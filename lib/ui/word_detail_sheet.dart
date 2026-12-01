import 'package:flutter_tts/flutter_tts.dart';
import 'package:material_ui/material_ui.dart';

import '../src/rust/api/engine.dart';
import '../src/rust/api/user.dart';
import 'theme.dart';

/// Opens the full entry for [entry]: definitions, audio, bookmark, kanji breakdown.
Future<void> showWordDetail(BuildContext context, WordEntry entry) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => WordDetailSheet(entry: entry),
    );

const _posLabels = {
  'n': 'Noun',
  'n-adv': 'Adverbial noun',
  'n-suf': 'Noun suffix',
  'n-pref': 'Noun prefix',
  'n-t': 'Temporal noun',
  'pn': 'Pronoun',
  'num': 'Numeric',
  'ctr': 'Counter',
  'v1': 'Ichidan verb',
  'v1-s': 'Ichidan verb (くれる)',
  'vk': 'Kuru verb',
  'vs': 'Suru verb',
  'vs-i': 'Suru verb',
  'vs-s': 'Suru verb (special)',
  'vz': 'Zuru verb',
  'vt': 'Transitive',
  'vi': 'Intransitive',
  'adj-i': 'i-Adjective',
  'adj-ix': 'i-Adjective (よい)',
  'adj-na': 'na-Adjective',
  'adj-no': 'の-Adjective',
  'adj-pn': 'Pre-noun adjectival',
  'adj-t': 'たる-Adjective',
  'adj-f': 'Prenominal',
  'adv': 'Adverb',
  'adv-to': 'Adverb (と)',
  'aux': 'Auxiliary',
  'aux-v': 'Auxiliary verb',
  'aux-adj': 'Auxiliary adjective',
  'conj': 'Conjunction',
  'cop': 'Copula',
  'exp': 'Expression',
  'int': 'Interjection',
  'pref': 'Prefix',
  'suf': 'Suffix',
  'prt': 'Particle',
};

/// Readable label for a JMdict POS code; unknown codes are shown as-is.
String posLabel(String code) =>
    _posLabels[code] ?? (code.startsWith('v5') ? 'Godan verb' : code);

SavedWord savedFrom(WordEntry e) => SavedWord(
  kanji: e.kanji,
  reading: e.reading,
  meanings: e.meanings,
  pos: e.pos,
);

WordEntry entryFrom(SavedWord w) => WordEntry(
  surface: w.kanji.isEmpty ? w.reading : w.kanji,
  lemma: w.kanji.isEmpty ? w.reading : w.kanji,
  kanji: w.kanji,
  reading: w.reading,
  meanings: w.meanings,
  pos: w.pos,
  charStart: 0,
  charEnd: 0,
  found: true,
);

class WordDetailSheet extends StatefulWidget {
  const WordDetailSheet({super.key, required this.entry});

  final WordEntry entry;

  @override
  State<WordDetailSheet> createState() => _WordDetailSheetState();
}

class _WordDetailSheetState extends State<WordDetailSheet> {
  final _tts = FlutterTts();
  List<KanjiEntry> _kanji = const [];
  bool _bookmarked = false;

  WordEntry get _e => widget.entry;

  @override
  void initState() {
    super.initState();
    _tts.setLanguage('ja-JP');
    try {
      _kanji = lookupKanji(text: _e.kanji.isNotEmpty ? _e.kanji : _e.surface);
      if (_e.found) {
        _bookmarked = isBookmarked(kanji: _e.kanji, reading: _e.reading);
        addHistory(word: savedFrom(_e));
      }
    } catch (e) {
      // History / breakdown are extras; the definition still shows without them.
      debugPrint('Word detail lookup failed: $e');
    }
  }

  @override
  void dispose() {
    _tts.stop();
    super.dispose();
  }

  void _toggleBookmark() {
    try {
      setBookmark(word: savedFrom(_e), bookmarked: !_bookmarked);
      setState(() => _bookmarked = !_bookmarked);
    } catch (e) {
      debugPrint('Bookmark failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = _e;
    final hasKanji = e.found && e.kanji.isNotEmpty;
    final headword = !e.found ? e.surface : (hasKanji ? e.kanji : e.reading);
    return DraggableScrollableSheet(
      initialChildSize: 0.6,
      minChildSize: 0.3,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scroll) => DecoratedBox(
        decoration: const BoxDecoration(
          color: Palette.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          border: Border.fromBorderSide(pillBorder),
        ),
        child: ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 32),
          children: [
            const Center(child: DragHandle()),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (hasKanji)
                        Text(e.reading, style: PaletteText.furigana),
                      Text(headword, style: PaletteText.headword),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Pronounce',
                  icon: const Icon(Icons.volume_up_outlined),
                  onPressed: () => _tts.speak(e.found ? e.reading : e.surface),
                ),
                if (e.found)
                  IconButton(
                    tooltip: _bookmarked ? 'Remove bookmark' : 'Bookmark',
                    icon: Icon(
                      _bookmarked ? Icons.bookmark : Icons.bookmark_border,
                      color: _bookmarked ? Palette.accent : Palette.primary,
                    ),
                    onPressed: _toggleBookmark,
                  ),
              ],
            ),
            if (e.found && e.surface != e.kanji && e.surface != e.reading)
              Text('as ${e.surface}', style: PaletteText.meta),
            if (e.pos.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [for (final p in e.pos) _Tag(posLabel(p))],
              ),
            ],
            const SizedBox(height: 14),
            if (!e.found)
              const Text('Not in dictionary', style: PaletteText.meta)
            else
              for (final (i, m) in e.meanings.indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 24,
                        child: Text('${i + 1}.', style: PaletteText.meta),
                      ),
                      Expanded(child: Text(m, style: PaletteText.definition)),
                    ],
                  ),
                ),
            if (_kanji.isNotEmpty) ...[
              const SizedBox(height: 10),
              const Divider(),
              const SizedBox(height: 6),
              const Text('Kanji', style: PaletteText.meta),
              const SizedBox(height: 8),
              for (final k in _kanji) _KanjiRow(k),
            ],
          ],
        ),
      ),
    );
  }
}

class DragHandle extends StatelessWidget {
  const DragHandle({super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: 32,
    height: 4,
    decoration: BoxDecoration(
      color: Palette.hairline,
      borderRadius: BorderRadius.circular(2),
    ),
  );
}

class _Tag extends StatelessWidget {
  const _Tag(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: const ShapeDecoration(shape: StadiumBorder(side: pillBorder)),
    child: Text(text, style: PaletteText.meta),
  );
}

class _KanjiRow extends StatelessWidget {
  const _KanjiRow(this.k);

  final KanjiEntry k;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 52,
          child: Text(k.kanji, style: PaletteText.kanjiGlyph),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(k.meanings.join(', '), style: PaletteText.definition),
              if (k.onyomi.isNotEmpty)
                Text('On  ${k.onyomi.join('、')}', style: PaletteText.meta),
              if (k.kunyomi.isNotEmpty)
                Text('Kun  ${k.kunyomi.join('、')}', style: PaletteText.meta),
              Text('${k.strokes} strokes', style: PaletteText.meta),
            ],
          ),
        ),
      ],
    ),
  );
}
