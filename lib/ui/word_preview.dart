import 'package:material_ui/material_ui.dart';

import '../src/rust/api/engine.dart';
import 'theme.dart';
import 'word_detail_sheet.dart';

/// Compact floating preview: furigana over a bold headword, 1–2 definition lines.
/// Tap or swipe up to open the full [WordDetailSheet].
class WordPreview extends StatelessWidget {
  const WordPreview({super.key, required this.entry});

  final WordEntry entry;

  @override
  Widget build(BuildContext context) {
    final hasKanji = entry.kanji.isNotEmpty;
    final found = entry.found;
    final card = Container(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
      decoration: BoxDecoration(
        color: Palette.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.fromBorderSide(pillBorder),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Center(child: DragHandle()),
          const SizedBox(height: 4),
          Text(
            found && hasKanji ? entry.reading : ' ',
            style: PaletteText.furigana,
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                !found
                    ? entry.surface
                    : hasKanji
                    ? entry.kanji
                    : entry.reading,
                style: PaletteText.headword,
              ),
              if (found &&
                  entry.surface != entry.kanji &&
                  entry.surface != entry.reading) ...[
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    entry.surface,
                    style: PaletteText.meta,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Text(
            found ? entry.meanings.take(3).join('; ') : 'Not in dictionary',
            style: found ? PaletteText.definition : PaletteText.meta,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => showWordDetail(context, entry),
      onVerticalDragEnd: (d) {
        if ((d.primaryVelocity ?? 0) < -150) showWordDetail(context, entry);
      },
      child: card,
    );
  }
}
