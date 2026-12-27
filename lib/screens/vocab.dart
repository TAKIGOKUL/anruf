import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../models.dart';
import '../services.dart';
import '../ui.dart';
import '../i18n.dart';

/// Words, organised: a search box, a level filter, a "practise now" card and a
/// grid of topics. Each topic opens a list grouped by word type, and any set of
/// words can be drilled as flashcards.
class VocabScreen extends StatefulWidget {
  const VocabScreen({super.key});
  @override
  State<VocabScreen> createState() => _VocabScreenState();
}

const _levelFilters = ['Alle', 'A1', 'A2', 'B1', 'B2', 'C1'];

List<(String, Set<String>)> get posGroups => [
  (L('Nomen', 'Nouns'), {'noun'}),
  (L('Verben', 'Verbs'), {'verb'}),
  (L('Adjektive', 'Adjectives'), {'adj'}),
  (L('Adverbien', 'Adverbs'), {'adv'}),
  (L('Redewendungen', 'Phrases'), {'phrase'}),
  (L('Kleine Wörter', 'Small words'), {'conj', 'prep', 'pron', 'det', 'particle', 'num'}),
];

class _VocabScreenState extends State<VocabScreen> {
  String _q = '';
  String _level = 'Alle';
  final _search = TextEditingController();

  bool _inLevel(VocabEntry v) => _level == 'Alle' || v.level == _level;

  List<VocabEntry> _results() {
    final q = Verifier.norm(_q).trim();
    if (q.isEmpty) return const [];
    final keys = Content.i.searchKey;
    final starts = <VocabEntry>[], contains = <VocabEntry>[];
    for (final v in Content.i.vocab) {
      final k = keys[v.id] ?? '';
      if (k.startsWith(q) || k.contains(' $q')) {
        starts.add(v);
      } else if (k.contains(q)) {
        contains.add(v);
      }
    }
    return [...starts, ...contains].take(80).toList();
  }

  /// Seen in a call but not yet learned: the best words to review first.
  List<VocabEntry> _toReview() => [
        for (final e in Store.i.words.entries)
          if (!e.value.learned && e.value.seen > 0 && Content.i.byId[e.key] != null) Content.i.byId[e.key]!,
      ].where(_inLevel).toList()
        ..sort((a, b) => Store.i.word(b.id).seen.compareTo(Store.i.word(a.id).seen));

  List<VocabEntry> _practiceSet() {
    final review = _toReview();
    final lvl = _level == 'Alle' ? Store.i.level : _level;
    final fresh = Content.i.wordsAt(lvl).where((v) => !Store.i.word(v.id).learned && !review.contains(v)).toList();
    return [...review, ...fresh].take(15).toList();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Store.i,
        builder: (context, _) {
          final total = Content.i.vocab.length;
          final learned = Store.i.learnedCount();
          final results = _results();
          return CustomScrollView(slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              sliver: SliverList.list(children: [
                Text(L('Wörter', 'Words'), style: Theme.of(context).textTheme.headlineLarge),
                const SizedBox(height: 4),
                Text(L('$learned von $total Wörtern gelernt', '$learned of $total words learned'), style: const TextStyle(color: C.muted)),
                const SizedBox(height: 8),
                Bar(total == 0 ? 0 : learned / total, color: C.blue, height: 6),
                const SizedBox(height: 14),
                TextField(
                  controller: _search,
                  onChanged: (v) => setState(() => _q = v),
                  decoration: InputDecoration(
                    hintText: L('Suchen: Deutsch oder Englisch', 'Search: German or English'),
                    prefixIcon: const Icon(Icons.search),
                    isDense: true,
                    suffixIcon: _q.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () => setState(() {
                              _search.clear();
                              _q = '';
                            }),
                          ),
                  ),
                ),
                const SizedBox(height: 4),
              ]),
            ),
            if (total == 0)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: Text(L('Die Wortliste wird noch geladen.', 'The word list is still loading.'), style: TextStyle(color: C.muted))),
              )
            else if (_q.trim().isNotEmpty) ...[
              if (results.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: Text(L('Keine Treffer', 'No matches'), style: TextStyle(color: C.muted))),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                  sliver: SliverList.builder(itemCount: results.length, itemBuilder: (_, i) => WordTile(results[i])),
                ),
            ] else ...[
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 52,
                  child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8), children: [
                    for (final f in _levelFilters)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(label: Text(f == 'Alle' ? L('Alle', 'All') : f), selected: _level == f, onSelected: (_) => setState(() => _level = f)),
                      ),
                  ]),
                ),
              ),
              SliverPadding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 0), sliver: SliverToBoxAdapter(child: _practiceCard())),
              SliverPadding(padding: EdgeInsets.fromLTRB(20, 22, 20, 10), sliver: SliverToBoxAdapter(child: Label(L('Themen', 'Topics')))),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                sliver: SliverGrid.builder(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    mainAxisExtent: 104,
                  ),
                  itemCount: _topics.length,
                  itemBuilder: (_, i) => _topicTile(_topics[i]),
                ),
              ),
            ],
          ]);
        },
      );

  List<String> get _topics => [for (final t in topicLabels.keys) if (Content.i.wordsIn(t).any(_inLevel)) t];

  Widget _practiceCard() {
    final review = _toReview();
    final set = _practiceSet();
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(colors: [Color(0xFF23304A), Color(0xFF1C1A24)], begin: Alignment.topLeft, end: Alignment.bottomRight),
      ),
      padding: const EdgeInsets.all(18),
      child: Row(children: [
        const Icon(Icons.style_outlined, color: C.blue, size: 34),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(L('Karteikarten', 'Flashcards'), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text(
              review.isEmpty
                  ? L('${set.length} neue Wörter auf deinem Niveau', '${set.length} new words at your level')
                  : L('${review.length} Wörter aus deinen Anrufen zum Wiederholen', '${review.length} words from your calls to review'),
              style: const TextStyle(color: C.muted, fontSize: 13),
            ),
          ]),
        ),
        Shimmer(
          child: FilledButton(
            onPressed: set.isEmpty ? null : () => openFlashcards(context, set, L('Üben', 'Practise')),
            child: Text(L('Üben', 'Practise')),
          ),
        ),
      ]),
    );
  }

  Widget _topicTile(String t) {
    final words = Content.i.wordsIn(t).where(_inLevel).toList();
    final done = words.where((v) => Store.i.word(v.id).learned).length;
    return Material(
      color: C.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TopicScreen(topic: t, level: _level))),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(topicIcons[t] ?? Icons.label_outline, color: C.amber, size: 20),
              const Spacer(),
              Text('$done/${words.length}', style: const TextStyle(color: C.muted, fontSize: 12)),
            ]),
            const Spacer(),
            Text(topicLabelOf(topicLabels, t) ?? t, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, height: 1.2)),
            const SizedBox(height: 8),
            Bar(words.isEmpty ? 0 : done / words.length, color: done == words.length && words.isNotEmpty ? C.green : C.blue, height: 4),
          ]),
        ),
      ),
    );
  }
}

const topicIcons = <String, IconData>{
  'daily_life': Icons.wb_sunny_outlined,
  'work': Icons.work_outline,
  'health_medical': Icons.local_hospital_outlined,
  'shopping_money': Icons.shopping_bag_outlined,
  'travel_transport': Icons.train_outlined,
  'housing': Icons.home_outlined,
  'food': Icons.restaurant_outlined,
  'social_feelings': Icons.favorite_outline,
  'bureaucracy': Icons.account_balance_outlined,
  'education': Icons.school_outlined,
  'media_tech': Icons.devices_outlined,
  'nature_weather': Icons.park_outlined,
  'time_numbers': Icons.schedule,
  'function_words': Icons.link,
  'opinion_argument': Icons.forum_outlined,
};

/// One topic, grouped by word type, with a New / Learned filter.
class TopicScreen extends StatefulWidget {
  final String topic, level;
  const TopicScreen({super.key, required this.topic, required this.level});
  @override
  State<TopicScreen> createState() => _TopicScreenState();
}

class _TopicScreenState extends State<TopicScreen> {
  String _show = 'Alle'; // Alle | Neu | Gelernt

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Store.i,
        builder: (context, _) {
          final all = Content.i.wordsIn(widget.topic).where((v) => widget.level == 'Alle' || v.level == widget.level).toList();
          final words = all.where((v) {
            final l = Store.i.word(v.id).learned;
            return _show == 'Alle' || (_show == 'Neu' ? !l : l);
          }).toList();
          // flatten into headers + entries so one lazy ListView can render it
          final rows = <Object>[];
          for (final (name, tags) in posGroups) {
            final g = words.where((v) => tags.contains(v.pos)).toList()..sort((a, b) => a.lemma.toLowerCase().compareTo(b.lemma.toLowerCase()));
            if (g.isEmpty) continue;
            rows.add('$name · ${g.length}');
            rows.addAll(g);
          }
          final other = words.where((v) => !posGroups.any((p) => p.$2.contains(v.pos))).toList();
          if (other.isNotEmpty) rows..add(L('Sonstiges · ${other.length}', 'Other · ${other.length}'))..addAll(other);
          final unlearned = all.where((v) => !Store.i.word(v.id).learned).toList();
          return Scaffold(
            appBar: AppBar(title: Text(topicLabelOf(topicLabels, widget.topic) ?? widget.topic)),
            floatingActionButton: unlearned.isEmpty
                ? null
                : Shimmer(
                    radius: const BorderRadius.all(Radius.circular(16)),
                    child: FloatingActionButton.extended(
                      onPressed: () => openFlashcards(context, unlearned.take(15).toList(), topicLabelOf(topicLabels, widget.topic) ?? ''),
                      icon: const Icon(Icons.style_outlined),
                      label: Text(L('Karteikarten', 'Flashcards')),
                    ),
                  ),
            body: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: SegmentedButton<String>(
                  segments: [
                    ButtonSegment(value: 'Alle', label: Text(L('Alle ${all.length}', 'All ${all.length}'))),
                    ButtonSegment(value: 'Neu', label: Text(L('Neu ${unlearned.length}', 'New ${unlearned.length}'))),
                    ButtonSegment(value: 'Gelernt', label: Text(L('Gelernt ${all.length - unlearned.length}', 'Learned ${all.length - unlearned.length}'))),
                  ],
                  selected: {_show},
                  showSelectedIcon: false,
                  onSelectionChanged: (v) => setState(() => _show = v.first),
                ),
              ),
              Expanded(
                child: rows.isEmpty
                    ? Center(child: Text(L('Nichts hier', 'Nothing here'), style: TextStyle(color: C.muted)))
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 90),
                        itemCount: rows.length,
                        itemBuilder: (_, i) {
                          final r = rows[i];
                          return r is String
                              ? Padding(padding: const EdgeInsets.fromLTRB(4, 14, 4, 8), child: Label(r))
                              : WordTile(r as VocabEntry);
                        },
                      ),
              ),
            ]),
          );
        },
      );
}

/// Words from the learner's calls that aren't learned yet, most seen first.
List<VocabEntry> wordsToReview() => [
      for (final e in Store.i.words.entries)
        if (!e.value.learned && e.value.seen > 0 && Content.i.byId[e.key]?.level == Store.i.level) Content.i.byId[e.key]!,
    ]..sort((a, b) => Store.i.word(b.id).seen.compareTo(Store.i.word(a.id).seen));

/// Review words first, then new words at the learner's level (15 at most).
List<VocabEntry> dailyPracticeSet() {
  final review = wordsToReview();
  final fresh = Content.i.wordsAt(Store.i.level).where((v) => !Store.i.word(v.id).learned && !review.contains(v)).toList();
  return [...review, ...fresh].take(15).toList();
}

Future<void> openFlashcards(BuildContext context, List<VocabEntry> words, String title) =>
    Navigator.push(context, MaterialPageRoute(fullscreenDialog: true, builder: (_) => FlashcardScreen(words: words, title: title)));

/// Tap to flip; "Kann ich" marks the word learned, "Noch nicht" brings it back
/// once more at the end of the round.
class FlashcardScreen extends StatefulWidget {
  final List<VocabEntry> words;
  final String title;
  const FlashcardScreen({super.key, required this.words, required this.title});
  @override
  State<FlashcardScreen> createState() => _FlashcardScreenState();
}

class _FlashcardScreenState extends State<FlashcardScreen> {
  late final List<VocabEntry> _queue = [...widget.words];
  final _retried = <int>{};
  int _known = 0, _done = 0;
  bool _flipped = false;

  VocabEntry? get _cur => _queue.isEmpty ? null : _queue.first;

  void _answer(bool known) {
    final v = _cur!;
    setState(() {
      _queue.removeAt(0);
      _flipped = false;
      if (known) {
        _known++;
        _done++;
        if (!Store.i.word(v.id).learned) Store.i.toggleLearned(v.id);
      } else if (_retried.add(v.id)) {
        _queue.add(v);
      } else {
        _done++;
      }
    });
    final n = _cur;
    if (n != null) Voice.i.say(n.spoken);
  }

  @override
  void initState() {
    super.initState();
    if (_cur != null) Voice.i.say(_cur!.spoken);
  }

  @override
  Widget build(BuildContext context) {
    final v = _cur;
    final total = widget.words.length;
    return Scaffold(
      appBar: AppBar(title: Text(L('Karteikarten · ${widget.title}', 'Flashcards · ${widget.title}'))),
      body: SafeArea(
        child: v == null
            ? _finished(total)
            : Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                child: Column(children: [
                  Bar(total == 0 ? 0 : _done / total, color: C.blue, height: 5),
                  const SizedBox(height: 6),
                  Align(alignment: Alignment.centerRight, child: Text('${_done + 1} / $total', style: const TextStyle(color: C.muted, fontSize: 12))),
                  const SizedBox(height: 10),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _flipped = !_flipped),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        child: Container(
                          key: ValueKey('${v.id}$_flipped'),
                          width: double.infinity,
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            color: _flipped ? C.surface2 : C.surface,
                            borderRadius: BorderRadius.circular(28),
                            border: Border.all(color: C.line),
                          ),
                          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                            LevelChip(v.level, small: true),
                            const SizedBox(height: 18),
                            Text(v.de, textAlign: TextAlign.center, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700)),
                            if (v.ipa.isNotEmpty) Text('/${v.ipa}/', style: const TextStyle(color: C.amber)),
                            IconButton(icon: const Icon(Icons.volume_up, color: C.amber), onPressed: () => Voice.i.say(v.spoken)),
                            const SizedBox(height: 10),
                            if (_flipped) ...[
                              Text(v.en, textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, color: C.blue)),
                              if (v.examples.isNotEmpty) ...[
                                const SizedBox(height: 16),
                                Text(v.examples.first.de, textAlign: TextAlign.center, style: const TextStyle(fontStyle: FontStyle.italic)),
                                Text(v.examples.first.en, textAlign: TextAlign.center, style: const TextStyle(color: C.muted, fontSize: 13)),
                              ],
                            ] else
                              Text(L('Tippen zum Umdrehen', 'Tap to flip'), style: TextStyle(color: C.muted, fontSize: 13)),
                          ]),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16), foregroundColor: C.amber),
                        onPressed: () => _answer(false),
                        icon: const Icon(Icons.replay),
                        label: Text(L('Noch nicht', 'Not yet')),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16), backgroundColor: C.green),
                        onPressed: () => _answer(true),
                        icon: const Icon(Icons.check),
                        label: Text(L('Kann ich', 'I know it')),
                      ),
                    ),
                  ]),
                ]),
              ),
      ),
    );
  }

  Widget _finished(int total) => Padding(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Icon(Icons.emoji_events_outlined, size: 72, color: C.amber),
          const SizedBox(height: 16),
          Text(L('Runde geschafft!', 'Round done!'), style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 8),
          Text(L('$_known von $total Wörtern kannst du jetzt.', 'You now know $_known of $total words.'), style: const TextStyle(color: C.muted)),
          const SizedBox(height: 28),
          FilledButton(onPressed: () => Navigator.pop(context), child: Text(L('Fertig', 'Done'))),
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
              tooltip: L('Aussprache', 'Pronunciation'),
              icon: const Icon(Icons.volume_up, color: C.amber),
              onPressed: () => Voice.i.say(v.spoken),
            ),
            IconButton(
              tooltip: learned ? L('Gelernt', 'Learned') : L('Als gelernt markieren', 'Mark as learned'),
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
              label: Text(_open ? L('Beispiele ausblenden', 'Hide examples') : L('Beispiele zeigen', 'Show examples')),
            ),
            const Spacer(),
            if (st != null && (st.seen > 0 || st.spoken > 0))
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Text(L('gehört ${st.seen}× · gesagt ${st.spoken}×', 'heard ${st.seen}× · said ${st.spoken}×'), style: const TextStyle(color: C.muted, fontSize: 11.5)),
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
