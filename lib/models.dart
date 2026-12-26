// Data models for Anruf. Content (vocab + scenarios) is bundled JSON;
// user progress is persisted by Store.

const levels = ['B1', 'B2', 'C1'];

class Example {
  final String de, en;
  const Example(this.de, this.en);
  factory Example.fromJson(Map j) => Example(j['de'] ?? '', j['en'] ?? '');
}

class VocabEntry {
  final int id;
  final String de, lemma, en, ipa, pos, level, topic, notes;
  final List<Example> examples;
  const VocabEntry({
    required this.id,
    required this.de,
    required this.lemma,
    required this.en,
    required this.ipa,
    required this.pos,
    required this.level,
    required this.topic,
    required this.notes,
    required this.examples,
  });

  factory VocabEntry.fromJson(Map j) => VocabEntry(
        id: (j['id'] as num).toInt(),
        de: j['de'] ?? '',
        lemma: j['lemma'] ?? j['de'] ?? '',
        en: j['en'] ?? '',
        ipa: j['ipa'] ?? '',
        pos: j['pos'] ?? '',
        level: j['level'] ?? 'B1',
        topic: j['topic'] ?? 'daily_life',
        notes: j['notes'] ?? '',
        examples: [for (final e in (j['examples'] as List? ?? [])) Example.fromJson(e)],
      );

  /// What the TTS should say: the display form without the plural suffix
  /// ("der Termin, -e" -> "der Termin").
  String get spoken => de.split(',').first.trim();
}

class Turn {
  final String callerDe, callerEn, hintEn, modelDe, modelEn, reactionDe, tip;
  final List<String> keywords;
  const Turn({
    required this.callerDe,
    required this.callerEn,
    required this.hintEn,
    required this.modelDe,
    required this.modelEn,
    required this.reactionDe,
    required this.tip,
    required this.keywords,
  });
  factory Turn.fromJson(Map j) => Turn(
        callerDe: j['caller_de'] ?? '',
        callerEn: j['caller_en'] ?? '',
        hintEn: j['hint_en'] ?? '',
        modelDe: j['model_answer_de'] ?? '',
        modelEn: j['model_answer_en'] ?? '',
        reactionDe: j['reaction_de'] ?? '',
        tip: j['tip'] ?? '',
        keywords: [for (final k in (j['keywords'] as List? ?? [])) '$k'],
      );
}

class Scenario {
  final String id, level, category, titleDe, titleEn, role, roleEn;
  final String introDe, introEn, function, grammar, outroDe, outroEn;
  final List<Turn> turns;
  const Scenario({
    required this.id,
    required this.level,
    required this.category,
    required this.titleDe,
    required this.titleEn,
    required this.role,
    required this.roleEn,
    required this.introDe,
    required this.introEn,
    required this.function,
    required this.grammar,
    required this.outroDe,
    required this.outroEn,
    required this.turns,
  });
  factory Scenario.fromJson(Map j) => Scenario(
        id: j['id'] ?? '',
        level: j['level'] ?? 'B1',
        category: j['category'] ?? 'daily_life',
        titleDe: j['title_de'] ?? '',
        titleEn: j['title_en'] ?? '',
        role: j['role'] ?? '',
        roleEn: j['role_en'] ?? '',
        introDe: j['intro_de'] ?? '',
        introEn: j['intro_en'] ?? '',
        function: j['function'] ?? '',
        grammar: j['grammar_focus'] ?? '',
        outroDe: j['outro_de'] ?? '',
        outroEn: j['outro_en'] ?? '',
        turns: [for (final t in (j['turns'] as List? ?? [])) Turn.fromJson(t)],
      );
}

class Opener {
  final String de, en;
  final List<String> followups;
  const Opener(this.de, this.en, this.followups);
  factory Opener.fromJson(Map j) =>
      Opener(j['de'] ?? '', j['en'] ?? '', [for (final f in (j['followups'] as List? ?? [])) '$f']);
}

class SmallTalk {
  final Map<String, List<Opener>> openers;
  final Map<String, List<String>> reactions; // positive / neutral / encourage
  final Map<String, List<String>> goodbyes; // per level
  const SmallTalk(this.openers, this.reactions, this.goodbyes);

  static const fallback = SmallTalk(
    {
      'B1': [Opener('Hallo! Schön, dass du rangehst. Wie war dein Tag heute?', 'Hi! How was your day today?', ['Ach, echt? Erzähl mal mehr!'])],
    },
    {
      'positive': ['Super, das freut mich!'],
      'neutral': ['Okay, verstehe.'],
      'encourage': ['Gut gesagt! Versuch es noch einmal etwas langsamer.'],
    },
    {
      'B1': ['Tschüss, bis zum nächsten Anruf!'],
    },
  );

  factory SmallTalk.fromJson(Map j) {
    List<String> strs(dynamic l) => [for (final s in (l as List? ?? [])) '$s'];
    return SmallTalk(
      {for (final l in levels) l: [for (final o in (j[l] as List? ?? [])) Opener.fromJson(o)]},
      {for (final e in (j['reactions'] as Map? ?? {}).entries) '${e.key}': strs(e.value)},
      {for (final e in (j['goodbyes'] as Map? ?? {}).entries) '${e.key}': strs(e.value)},
    );
  }
}

/// One finished (or abandoned) call.
class CallRecord {
  final DateTime start;
  final int seconds;
  final String level, scenarioId, scenarioTitle, category;
  final int turnsDone, turnsTotal, attempts;
  final double accuracy; // 0..1 mean best match score of verified turns
  final List<int> wordIds; // vocab practised in this call
  final bool completed;
  const CallRecord({
    required this.start,
    required this.seconds,
    required this.level,
    required this.scenarioId,
    required this.scenarioTitle,
    required this.category,
    required this.turnsDone,
    required this.turnsTotal,
    required this.attempts,
    required this.accuracy,
    required this.wordIds,
    required this.completed,
  });
  Map<String, dynamic> toJson() => {
        'start': start.toIso8601String(),
        'seconds': seconds,
        'level': level,
        'scenarioId': scenarioId,
        'scenarioTitle': scenarioTitle,
        'category': category,
        'turnsDone': turnsDone,
        'turnsTotal': turnsTotal,
        'attempts': attempts,
        'accuracy': accuracy,
        'wordIds': wordIds,
        'completed': completed,
      };
  factory CallRecord.fromJson(Map j) => CallRecord(
        start: DateTime.parse(j['start']),
        seconds: j['seconds'] ?? 0,
        level: j['level'] ?? 'B1',
        scenarioId: j['scenarioId'] ?? '',
        scenarioTitle: j['scenarioTitle'] ?? '',
        category: j['category'] ?? '',
        turnsDone: j['turnsDone'] ?? 0,
        turnsTotal: j['turnsTotal'] ?? 0,
        attempts: j['attempts'] ?? 0,
        accuracy: (j['accuracy'] as num? ?? 0).toDouble(),
        wordIds: [for (final w in (j['wordIds'] as List? ?? [])) (w as num).toInt()],
        completed: j['completed'] ?? false,
      );
}

class Note {
  final String id;
  final DateTime created;
  final String text, source; // source: scenario title or "Wörterbuch"
  final String? quoteDe, quoteEn;
  const Note({required this.id, required this.created, required this.text, required this.source, this.quoteDe, this.quoteEn});
  Map<String, dynamic> toJson() =>
      {'id': id, 'created': created.toIso8601String(), 'text': text, 'source': source, 'quoteDe': quoteDe, 'quoteEn': quoteEn};
  factory Note.fromJson(Map j) => Note(
        id: j['id'],
        created: DateTime.parse(j['created']),
        text: j['text'] ?? '',
        source: j['source'] ?? '',
        quoteDe: j['quoteDe'],
        quoteEn: j['quoteEn'],
      );
}

/// Learning state for one vocab word.
class WordState {
  int seen; // times heard/seen in calls
  int spoken; // times the learner said it correctly
  DateTime? learnedAt; // set when spoken >= 1 or marked manually
  WordState({this.seen = 0, this.spoken = 0, this.learnedAt});
  bool get learned => learnedAt != null;
  Map<String, dynamic> toJson() => {'s': seen, 'p': spoken, 'l': learnedAt?.toIso8601String()};
  factory WordState.fromJson(Map j) =>
      WordState(seen: j['s'] ?? 0, spoken: j['p'] ?? 0, learnedAt: j['l'] == null ? null : DateTime.parse(j['l']));
}

const categoryLabels = {
  'medical': 'Gesundheit',
  'daily_life': 'Alltag',
  'work': 'Arbeit',
  'housing': 'Wohnen',
  'bureaucracy': 'Behörden',
  'shopping': 'Einkaufen',
  'travel': 'Reisen',
  'social': 'Soziales',
  'opinion': 'Meinung',
  'functions': 'Redemittel',
  'smalltalk': 'Smalltalk',
};

const topicLabels = {
  'daily_life': 'Alltag',
  'work': 'Arbeit',
  'health_medical': 'Gesundheit & Medizin',
  'shopping_money': 'Einkaufen & Geld',
  'travel_transport': 'Reisen & Verkehr',
  'housing': 'Wohnen',
  'food': 'Essen',
  'social_feelings': 'Gefühle & Beziehungen',
  'bureaucracy': 'Behörden',
  'education': 'Bildung',
  'media_tech': 'Medien & Technik',
  'nature_weather': 'Natur & Wetter',
  'time_numbers': 'Zeit & Zahlen',
  'function_words': 'Funktionswörter',
  'opinion_argument': 'Meinung & Argumente',
};
