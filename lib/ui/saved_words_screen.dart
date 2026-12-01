import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../src/rust/api/user.dart';
import 'theme.dart';
import 'word_detail_sheet.dart';

/// History and bookmarks from `user_data.db`; bookmarks export to Anki CSV.
class SavedWordsScreen extends StatefulWidget {
  const SavedWordsScreen({super.key});

  @override
  State<SavedWordsScreen> createState() => _SavedWordsScreenState();
}

class _SavedWordsScreenState extends State<SavedWordsScreen> {
  List<SavedWord> _history = const [];
  List<SavedWord> _bookmarks = const [];

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    try {
      setState(() {
        _history = listHistory();
        _bookmarks = listBookmarks();
      });
    } catch (e) {
      debugPrint('Loading saved words failed: $e');
    }
  }

  Future<void> _open(SavedWord w) async {
    await showWordDetail(context, entryFrom(w));
    _reload(); // the sheet may have toggled a bookmark
  }

  Future<void> _export(BuildContext buttonContext) async {
    final box = buttonContext.findRenderObject() as RenderBox?;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final file = File(
        '${(await getTemporaryDirectory()).path}/kanji_ocr_bookmarks.csv',
      );
      await file.writeAsString(bookmarksCsv(), flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'text/csv')],
          subject: 'Kanji OCR bookmarks',
          // Required on iPad, where the share sheet is a popover.
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Export failed: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Saved'),
          actions: [
            Builder(
              builder: (c) => TextButton.icon(
                onPressed: _bookmarks.isEmpty ? null : () => _export(c),
                icon: const Icon(Icons.ios_share, size: 18),
                label: const Text('Export CSV'),
              ),
            ),
          ],
          bottom: const TabBar(
            labelColor: Palette.primary,
            unselectedLabelColor: Palette.secondary,
            indicatorColor: Palette.accent,
            tabs: [
              Tab(text: 'History'),
              Tab(text: 'Bookmarks'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _WordList(_history, 'Words you open appear here.', _open),
            _WordList(_bookmarks, 'Bookmark a word to save it.', _open),
          ],
        ),
      ),
    );
  }
}

class _WordList extends StatelessWidget {
  const _WordList(this.words, this.empty, this.onTap);

  final List<SavedWord> words;
  final String empty;
  final ValueChanged<SavedWord> onTap;

  @override
  Widget build(BuildContext context) {
    if (words.isEmpty) {
      return Center(child: Text(empty, style: PaletteText.meta));
    }
    return ListView.separated(
      itemCount: words.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (_, i) {
        final w = words[i];
        return InkWell(
          onTap: () => onTap(w),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      w.kanji.isEmpty ? w.reading : w.kanji,
                      style: PaletteText.headword.copyWith(fontSize: 20),
                    ),
                    if (w.kanji.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Text(w.reading, style: PaletteText.meta),
                    ],
                  ],
                ),
                Text(
                  w.meanings.join('; '),
                  style: PaletteText.definition,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
