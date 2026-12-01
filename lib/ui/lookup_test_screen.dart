import 'package:material_ui/material_ui.dart';

import '../src/rust/api/engine.dart';

/// Phase 2 test bench: type Japanese text, see segmentation + dictionary hits.
class LookupTestScreen extends StatefulWidget {
  const LookupTestScreen({super.key});

  @override
  State<LookupTestScreen> createState() => _LookupTestScreenState();
}

class _LookupTestScreenState extends State<LookupTestScreen> {
  List<WordEntry> _results = const [];
  Duration? _elapsed;
  String? _error;

  void _analyze(String text) {
    if (text.trim().isEmpty) {
      setState(() {
        _results = const [];
        _elapsed = null;
        _error = null;
      });
      return;
    }
    final sw = Stopwatch()..start();
    try {
      final results = analyzeText(text: text);
      sw.stop();
      setState(() {
        _results = results;
        _elapsed = sw.elapsed;
        _error = null;
      });
    } catch (e) {
      setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Lookup test')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              autofocus: true,
              style: const TextStyle(fontSize: 22),
              decoration: const InputDecoration(
                hintText: '使っていない',
                border: OutlineInputBorder(),
              ),
              onChanged: _analyze,
            ),
            const SizedBox(height: 8),
            Text(
              _error ??
                  (_elapsed == null
                      ? ''
                      : '${_results.length} words · ${_elapsed!.inMicroseconds} µs'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: _error != null ? theme.colorScheme.error : null,
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.separated(
                itemCount: _results.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (_, i) => _WordTile(entry: _results[i]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WordTile extends StatelessWidget {
  const _WordTile({required this.entry});

  final WordEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final headword = entry.kanji.isNotEmpty ? entry.kanji : entry.reading;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${entry.surface}  →  ${entry.lemma}',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 4),
          if (!entry.found)
            Text('not found', style: theme.textTheme.bodyMedium)
          else ...[
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: headword,
                    style: const TextStyle(fontSize: 24),
                  ),
                  if (entry.kanji.isNotEmpty)
                    TextSpan(
                      text: '  【${entry.reading}】',
                      style: theme.textTheme.titleMedium,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Text(
              entry.meanings.take(3).join('; '),
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ],
      ),
    );
  }
}
