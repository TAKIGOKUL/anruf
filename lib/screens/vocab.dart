import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../models.dart';
import '../services.dart';
import '../ui.dart';

class VocabScreen extends StatefulWidget {
  const VocabScreen({super.key});
  @override
  State<VocabScreen> createState() => _VocabScreenState();
}

class _VocabScreenState extends State<VocabScreen> {
  String _q = '';
  String _filter = 'Alle'; // Alle | Gelernt | Neu | A1..C1
  String? _topic;

  static const _filters = ['Alle', 'Gelernt', 'Neu', 'A1', 'A2', 'B1', 'B2', 'C1'];

  List<VocabEntry> _items() {
    final q = Verifier.norm(_q);
    return Content.i.vocab.where((v) {
      final st = Store.i.words[v.id];
      final learned = st?.learned ?? false;
      if (_filter == 'Gelernt' && !learned) return false;
      if (_filter == 'Neu' && learned) return false;
      if (_filter.length == 2 && v.level != _filter) return false;
      if (_topic != null && v.topic != _topic) return false;
      if (q.isNotEmpty && !Verifier.norm(v.de).contains(q) && !v.en.toLowerCase().contains(_q.toLowerCase())) return false;
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Store.i,
        builder: (context, _) {
          final items = _items();
          final total = Content.i.vocab.length;
          return Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Wörterbuch', style: Theme.of(context).textTheme.headlineLarge),
                const SizedBox(height: 4),
                Text('${Store.i.learnedCount()} von $total Kernwörtern gelernt', style: const TextStyle(color: C.muted)),
                const SizedBox(height: 8),
                Bar(total == 0 ? 0 : Store.i.learnedCount() / total, color: C.blue, height: 6),
                const SizedBox(height: 14),
                TextField(
                  onChanged: (v) => setState(() => _q = v),
                  decoration: const InputDecoration(hintText: 'Suchen: Deutsch oder Englisch', prefixIcon: Icon(Icons.search), isDense: true),
                ),
              ]),
            ),
            SizedBox(
              height: 52,
              child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8), children: [
                for (final f in _filters)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(label: Text(f), selected: _filter == f, onSelected: (_) => setState(() => _filter = f)),
                  ),
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ActionChip(
                    avatar: const Icon(Icons.category_outlined, size: 16),
                    label: Text(_topic == null ? 'Thema' : topicLabels[_topic] ?? _topic!),
                    onPressed: _pickTopic,
                  ),
                ),
              ]),
            ),
            Expanded(
              child: total == 0
                  ? const Center(child: Padding(padding: EdgeInsets.all(32), child: Text('Die Wortliste wird noch geladen.', style: TextStyle(color: C.muted))))
                  : items.isEmpty
                      ? const Center(child: Text('Keine Treffer', style: TextStyle(color: C.muted)))
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                          itemCount: items.length,
                          itemBuilder: (_, i) => WordTile(items[i]),
                        ),
            ),
          ]);
        },
      );

  void _pickTopic() => showModalBottomSheet(
        context: context,
        backgroundColor: C.surface,
        builder: (c) => ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(vertical: 12), children: [
          ListTile(title: const Text('Alle Themen'), onTap: () {
            setState(() => _topic = null);
            Navigator.pop(c);
          }),
          for (final e in topicLabels.entries)
            ListTile(
              title: Text(e.value),
              trailing: Text('${Content.i.vocab.where((v) => v.topic == e.key).length}', style: const TextStyle(color: C.muted)),
              selected: _topic == e.key,
              onTap: () {
                setState(() => _topic = e.key);
                Navigator.pop(c);
              },
            ),
        ]),
      );
}

class WordTile extends StatefulWidget {
  final VocabEntry v;
  const WordTile(this.v, {super.key});
  @override
  State<WordTile> createState() => _WordTileState();
}

class _WordTileState extends State<WordTile> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final v = widget.v;
    final st = Store.i.words[v.id];
    final learned = st?.learned ?? false;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: CardBox(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(child: Text(v.de, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600))),
                  const SizedBox(width: 8),
                  LevelChip(v.level, small: true),
                ]),
                const SizedBox(height: 2),
                if (v.ipa.isNotEmpty) Text('/${v.ipa}/', style: const TextStyle(color: C.amber, fontSize: 13)),
                Text(v.en, style: const TextStyle(color: C.muted)),
              ]),
            ),
            IconButton(
              tooltip: 'Aussprache',
              icon: const Icon(Icons.volume_up, color: C.amber),
              onPressed: () => Voice.i.say(v.spoken),
            ),
            IconButton(
              tooltip: learned ? 'Gelernt' : 'Als gelernt markieren',
              icon: Icon(learned ? Icons.check_circle : Icons.radio_button_unchecked, color: learned ? C.green : C.muted),
              onPressed: () => Store.i.toggleLearned(v.id),
            ),
          ]),
          if (v.notes.isNotEmpty) Text(v.notes, style: const TextStyle(color: C.muted, fontSize: 12, fontStyle: FontStyle.italic)),
          Row(children: [
            TextButton.icon(
              style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
              onPressed: () => setState(() => _open = !_open),
              icon: Icon(_open ? Icons.expand_less : Icons.format_quote, size: 18),
              label: Text(_open ? 'Beispiele ausblenden' : 'Beispiele zeigen'),
            ),
            const Spacer(),
            if (st != null && (st.seen > 0 || st.spoken > 0))
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Text('gehört ${st.seen}× · gesagt ${st.spoken}×', style: const TextStyle(color: C.muted, fontSize: 11.5)),
              ),
          ]),
          if (_open)
            for (final e in v.examples)
              Padding(
                padding: const EdgeInsets.only(top: 6, right: 4),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(e.de, style: const TextStyle(fontSize: 15, height: 1.3)),
                      Text(e.en, style: const TextStyle(color: C.muted, fontSize: 13)),
                    ]),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.play_circle_outline, size: 22),
                    onPressed: () => Voice.i.say(e.de),
                  ),
                ]),
              ),
        ]),
      ),
    );
  }
}
