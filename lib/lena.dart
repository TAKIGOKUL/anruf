import 'dart:math';

import 'models.dart';

/// Lena's conversation brain when no offline language model is installed.
///
/// The old flow answered every learner turn with a random stock phrase and the
/// next scripted line, whatever the learner said. This class looks at the
/// answer first: mood, topic, whether the learner asked Lena something back,
/// whether it was English, very short or skipped, and a handful of typical
/// beginner mistakes. Lena then acknowledges what was said, recasts one
/// mistake gently, mirrors the topic and asks a follow-up that fits.
///
/// Pure Dart (no Flutter), so it can be unit-tested and replayed in a test chat.
class Lena {
  final Random _rng;
  final _usedFollowups = <String>{};
  final _usedRules = <String>{};
  int _aboutMe = 0;

  /// The learner's first name once they have said it ("Mein Name ist Alex").
  String? name;
  static final _nameRe = RegExp(r'(?:mein name ist|ich hei(?:ß|ss)e|ich bin der|ich bin die)\s+([A-ZÄÖÜ][\wäöüß-]+)', caseSensitive: false);

  String? _learnName(String answer) {
    final m = _nameRe.firstMatch(answer);
    if (m == null) return null;
    final n = m[1]!;
    if (Lena._de.contains(n.toLowerCase())) return null;
    return name = n[0].toUpperCase() + n.substring(1);
  }

  Lena([Random? rng]) : _rng = rng ?? Random();

  // ───────────────────────── analysis

  static String norm(String s) => s
      .toLowerCase()
      .replaceAll('ä', 'ae')
      .replaceAll('ö', 'oe')
      .replaceAll('ü', 'ue')
      .replaceAll('ß', 'ss')
      .replaceAll(RegExp(r"[^a-z0-9 ]"), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static List<String> tokens(String s) => norm(s).split(' ').where((t) => t.isNotEmpty).toList();

  static const _en = {
    'i',
    'the',
    'is',
    'was',
    'my',
    'and',
    'it',
    'today',
    'work',
    'good',
    'very',
    'went',
    'to',
    'have',
    'had',
    'you',
    'yes',
    'no',
    'not',
    'what',
    'how',
    'did',
    'day',
    'fine',
    'tired',
    'with',
    'of',
    'at',
    'am',
    'sorry',
    'don',
    'understand',
    'know',
    'please',
    'repeat',
    'again',
    'slowly',
    'want',
    'need',
    'can',
  };
  static const _de = {
    'ich',
    'der',
    'die',
    'das',
    'und',
    'ist',
    'war',
    'habe',
    'bin',
    'nicht',
    'heute',
    'mein',
    'meine',
    'mit',
    'gut',
    'sehr',
    'auch',
    'es',
    'ein',
    'eine',
    'zu',
    'auf',
    'aber',
    'mir',
    'dir',
    'du',
    'wir',
    'gestern',
    'ja',
    'nein',
  };

  static Analysis analyze(String de) {
    final raw = de.trim();
    final t = tokens(raw);
    final n = norm(raw);
    final enHits = t.where(_en.contains).length, deHits = t.where(_de.contains).length;
    final skipped = raw.isEmpty || raw == '…';
    final english = !skipped && t.length >= 2 && enHits > deHits && enHits >= 2;
    bool has(Iterable<String> words) => words.any((w) => RegExp('(^| )$w').hasMatch(n));
    final confused = has([
      'verstehe nicht',
      'versteh nicht',
      'wie bitte',
      'noch mal',
      'nochmal',
      'langsam',
      'keine ahnung',
      'dont understand',
      'don t understand',
      'what do you mean',
      'repeat',
      'sorry',
    ]);
    final positive =
        has(['gut', 'super', 'toll', 'schoen', 'prima', 'entspannt', 'lecker', 'froh', 'gluecklich', 'klasse', 'spass', 'perfekt']) &&
        !has(['nicht gut', 'nicht so gut', 'nicht schoen']);
    final negative = has([
      'muede',
      'schlecht',
      'stress',
      'anstrengend',
      'krank',
      'langweilig',
      'traurig',
      'nicht gut',
      'nicht so gut',
      'kopfschmerz',
      'kaputt',
      'schwer',
      'schwierig',
      'genervt',
    ]);
    final asksBack =
        raw.contains('?') ||
        has(['und du', 'und dir', 'und bei dir', 'und ihnen', 'und sie', 'wie geht es dir', 'wie gehts dir', 'was machst du', 'was hast du']);
    String? topic;
    for (final e in _topics.entries) {
      if (e.value.$1.any((k) => RegExp('(^| )$k').hasMatch(n))) {
        topic = e.key;
        break;
      }
    }
    return Analysis(
      tokens: t,
      skipped: skipped,
      english: english,
      confused: confused,
      short: !skipped && !english && t.length <= 2,
      positive: positive && !negative,
      negative: negative,
      asksBack: asksBack,
      topic: topic,
    );
  }

  // topic → (stems, mirror, follow-ups)
  static const _topics = <String, (List<String>, List<String>, List<String>)>{
    'work': (
      ['arbeit', 'gearbeitet', 'buero', 'job', 'meeting', 'chef', 'kollege', 'projekt', 'firma'],
      ['Arbeit kann ganz schön anstrengend sein.', 'Ah, ein Arbeitstag also.'],
      ['Was machst du eigentlich beruflich?', 'Was war heute das Wichtigste bei der Arbeit?', 'Arbeitest du lieber im Büro oder zu Hause?'],
    ),
    'code': (
      ['programm', 'code', 'app', 'computer', 'software', 'website', 'robot'],
      ['Oh, du programmierst? Spannend!', 'Technik, cool!'],
      ['Woran arbeitest du gerade?', 'Welche Programmiersprache magst du am liebsten?'],
    ),
    'study': (
      ['lern', 'gelernt', 'deutsch', 'kurs', 'uni', 'studier', 'pruefung', 'schule', 'buch', 'vokabel'],
      ['Lernen kostet Energie, aber es lohnt sich.', 'Fleißig, fleißig!'],
      ['Was ist für dich am schwierigsten beim Deutschlernen?', 'Wie lernst du am liebsten?', 'Warum lernst du Deutsch?'],
    ),
    'sport': (
      ['sport', 'jogg', 'laufen', 'gelaufen', 'fitness', 'gym', 'fussball', 'yoga', 'schwimm', 'spazier', 'fahrrad'],
      ['Bewegung tut gut!', 'Sport, super!'],
      ['Wie oft machst du Sport?', 'Was ist dein Lieblingssport?'],
    ),
    'food': (
      ['koch', 'gegessen', 'essen', 'abendessen', 'fruehstueck', 'mittagessen', 'pizza', 'reis', 'curry', 'nudel', 'kaffee', 'tee', 'brot'],
      ['Mmh, das klingt lecker.', 'Essen ist immer ein gutes Thema!'],
      ['Was kochst du am liebsten?', 'Hast du das selbst gemacht?', 'Was isst man bei dir zu Hause typischerweise?'],
    ),
    'people': (
      ['freund', 'familie', 'mutter', 'vater', 'mama', 'papa', 'bruder', 'schwester', 'kinder', 'eltern', 'partner'],
      ['Schön, Zeit mit lieben Menschen zu verbringen.', 'Ach, wie schön.'],
      ['Was habt ihr zusammen gemacht?', 'Siehst du sie oft?'],
    ),
    'media': (
      ['film', 'serie', 'netflix', 'musik', 'lesen', 'gelesen', 'youtube', 'spiel', 'video'],
      ['Gute Idee zum Entspannen.', 'Oh, nett!'],
      ['Was schaust du gerade?', 'Kannst du mir etwas empfehlen?', 'Was hörst du gern?'],
    ),
    'sleep': (
      ['muede', 'schlaf', 'geschlafen', 'bett', 'ausruhen'],
      ['Dann gönn dir heute ordentlich Schlaf.', 'Oh, du klingst müde.'],
      ['Wann gehst du normalerweise ins Bett?', 'Was machst du, um dich zu entspannen?'],
    ),
    'weather': (
      ['wetter', 'regen', 'sonne', 'kalt', 'warm', 'heiss', 'schnee', 'wind'],
      ['In Berlin ist es heute auch ziemlich grau.', 'Das Wetter macht viel aus, oder?'],
      ['Magst du lieber Sommer oder Winter?', 'Was machst du gern bei diesem Wetter?'],
    ),
    'shopping': (
      ['einkauf', 'eingekauft', 'supermarkt', 'gekauft', 'markt', 'laden'],
      ['Einkaufen gehört dazu.', 'Ah, Besorgungen.'],
      ['Was hast du gekauft?', 'Wo kaufst du am liebsten ein?'],
    ),
    'travel': (
      ['reise', 'urlaub', 'deutschland', 'berlin', 'zug', 'bus', 'flug', 'fahren', 'gefahren', 'stadt'],
      ['Reisen ist toll.', 'Oh, unterwegs!'],
      ['Warst du schon mal in Deutschland?', 'Wohin möchtest du als Nächstes reisen?'],
    ),
  };

  static const _genericFollowups = [
    'Was hast du heute sonst noch gemacht?',
    'Und was hast du heute Abend noch vor?',
    'Was war heute das Schönste für dich?',
    'Was machst du am Wochenende?',
  ];

  // Lena's own small answers when the learner asks back ("Und du?").
  static const _aboutLena = [
    'Mir geht es gut, danke! Ich war heute in einem Café in Kreuzberg und habe gelesen.',
    'Bei mir war es ruhig. Ich habe gekocht: Gemüsesuppe, ganz einfach.',
    'Ich bin ein bisschen müde, ich hatte heute viele Telefonate. Aber mit dir zu sprechen macht Spaß!',
    'Ich war heute joggen im Tempelhofer Feld. Es war kalt, aber schön.',
  ];

  // Lena answers simple questions about herself directly.
  static final _questionsToLena = <(RegExp, String)>[
    (RegExp(r'woher kommst du|wo kommst du her|wo wohnst du'), 'Ich komme aus Berlin und wohne in Kreuzberg.'),
    (RegExp(r'wie alt bist du'), 'Ich bin 29.'),
    (RegExp(r'was machst du beruflich|was arbeitest du|was ist dein beruf|wo arbeitest du'), 'Ich arbeite als Grafikdesignerin, meistens von zu Hause.'),
    (RegExp(r'wie heisst du|wer bist du'), 'Ich bin Lena, deine Gesprächspartnerin aus Berlin.'),
    (RegExp(r'was machst du (gern|gerne)|was sind deine hobbys|hast du hobbys'), 'Ich gehe gern joggen, koche viel und lese abends.'),
    (RegExp(r'wie ist das wetter|wie ist das wetter bei dir'), 'In Berlin ist es gerade grau und kühl, typisch Winter.'),
  ];

  String? _answerQuestion(String answer) {
    final n = norm(answer);
    for (final (re, reply) in _questionsToLena) {
      if (re.hasMatch(n)) return reply;
    }
    return null;
  }

  final _usedReactions = <String>{};

  /// Picks a reaction Lena hasn't used yet in this call, so she doesn't sound like a loop.
  String _fresh(List<String> options) {
    final left = options.where((o) => !_usedReactions.contains(o)).toList();
    final r = _pick(left.isEmpty ? options : left);
    _usedReactions.add(r);
    return r;
  }

  static const _stopNouns = {'Ich', 'Du', 'Er', 'Sie', 'Es', 'Wir', 'Ihr', 'Heute', 'Gestern', 'Morgen', 'Hause', 'Tag', 'Abend', 'Name', 'Jahre', 'Deutsch', 'Lena'};

  /// A noun the learner mentioned (capitalised, not at the start of a sentence), to echo back.
  static String? echoNoun(String answer) {
    for (final m in RegExp(r'(?<=[a-zäöüß,]\s)([A-ZÄÖÜ][a-zäöüß]{3,})\b').allMatches(answer)) {
      final w = m[1]!;
      if (!_stopNouns.contains(w)) return w;
    }
    return null;
  }

  // ───────────────────────── gentle correction (one at a time)

  static const _sein = {'habe': 'bin', 'hast': 'bist', 'hat': 'ist', 'haben': 'sind', 'habt': 'seid'};
  static final _rules = <(String, RegExp, String Function(Match), String)>[
    (
      'sein-perfekt',
      RegExp(
        r'\b(ich|du|er|sie|es|wir|ihr)\s+(habe|hast|hat|haben|habt)\b([^.?!]*?)\b(gegangen|gefahren|gekommen|geflogen|gelaufen|geblieben|gewesen|aufgestanden|eingeschlafen|passiert|geworden|gereist|umgezogen|losgefahren)\b',
        caseSensitive: false,
      ),
      (m) => '${m[1]} ${_sein[m[2]!.toLowerCase()]}${m[3]}${m[4]}',
      'Bei Bewegung und Veränderung nimmt man „sein“.',
    ),
    (
      'verb-zweite',
      RegExp(
        r'^((?:ja|nein|aber|und|also|okay)[,.]?\s+)?(heute|gestern|morgen|dann|danach|jetzt|abends|später|am abend|am morgen|am wochenende)\s+(ich|du|er|sie|wir|ihr)\s+(\w+)',
        caseSensitive: false,
      ),
      (m) => '${m[1] ?? ''}${m[1] == null ? _cap(m[2]!) : m[2]!.toLowerCase()} ${m[4]} ${m[3]!.toLowerCase()}',
      'Das Verb steht an zweiter Stelle.',
    ),
    (
      'mir-ist',
      RegExp(r'\bich bin (kalt|warm|heiß|heiss|langweilig)\b', caseSensitive: false),
      (m) => 'mir ist ${m[1]}',
      'Für Gefühle wie kalt oder langweilig sagt man „mir ist …“.',
    ),
    (
      'mir-geht',
      RegExp(r'\bich bin (gut|sehr gut|okay|ok|nicht so gut)\b(?!\s+in)', caseSensitive: false),
      (m) => 'mir geht es ${m[1]}',
      '„Ich bin gut“ ist Englisch gedacht.',
    ),
    ('alter', RegExp(r'\bich habe (\d+) jahre?\b', caseSensitive: false), (m) => 'ich bin ${m[1]} Jahre alt', 'Beim Alter benutzt man „sein“.'),
    (
      'akkusativ',
      RegExp(
        r'\b(möchte|moechte|will|habe|kaufe|brauche|trinke|esse|hatte)\s+ein\s+(kaffee|tee|hund|termin|computer|apfel|salat|film|kuchen|job|tisch|saft|wein)\b',
        caseSensitive: false,
      ),
      (m) => '${m[1]} einen ${_cap(m[2]!)}',
      'Maskulin im Akkusativ: „einen“.',
    ),
    (
      'nach-hause',
      RegExp(r'\b(gehe|fahre|komme|gehen|fahren|kommen|gegangen|gefahren|gekommen)\s+zu hause\b', caseSensitive: false),
      (m) => '${m[1]} nach Hause',
      'Richtung: „nach Hause“, Ort: „zu Hause“.',
    ),
    (
      'zu-hause',
      RegExp(r'\b(bin|war|bleibe|blieb|sind|waren)\s+nach hause\b', caseSensitive: false),
      (m) => '${m[1]} zu Hause',
      'Ort: „zu Hause“, Richtung: „nach Hause“.',
    ),
    (
      'nebensatz',
      RegExp(
        r'\b(weil|dass|wenn|ob|obwohl)\s+(ich|du|er|sie|es|wir|ihr)\s+(bin|bist|ist|sind|seid|habe|hast|hat|haben|habt|muss|musst|kann|kannst|will|willst|war|hatte|möchte)\s+([^.,!?]+)',
        caseSensitive: false,
      ),
      (m) => '${m[1]} ${m[2]} ${m[4]!.trim()} ${m[3]}',
      'Nach „weil“, „dass“ und „wenn“ steht das Verb am Ende.',
    ),
    (
      'modal-zu',
      RegExp(r'\b([Mm]öchte|[Ww]ill|[Kk]ann|[Mm]uss|[Ss]oll|[Dd]arf|[Mm]öchten|[Ww]ollen|[Kk]önnen|[Mm]üssen)\s+zu\s+([a-zäöü]\w*en)\b'),
      (m) => '${m[1]} ${m[2]}',
      'Nach „möchte“, „kann“ oder „muss“ kommt der Infinitiv ohne „zu“.',
    ),
    (
      'zur',
      RegExp(r'\b(gehe|fahre|gehen|fahren|gegangen|gefahren|komme|laufe)((?:\s+(?:ich|du|er|sie|wir|ihr))?)\s+zu\s+(arbeit|schule|uni|universität|bank|post|apotheke|party)\b', caseSensitive: false),
      (m) => '${m[1]}${m[2]} zur ${_cap(m[3]!)}',
      'Feminin: „zu der“ wird „zur“.',
    ),
    (
      'zum',
      RegExp(r'\b(gehe|fahre|gehen|fahren|gegangen|gefahren|komme|laufe)((?:\s+(?:ich|du|er|sie|wir|ihr))?)\s+zu\s+(arzt|zahnarzt|bahnhof|supermarkt|friseur|training|essen|sport)\b', caseSensitive: false),
      (m) => '${m[1]}${m[2]} zum ${_cap(m[3]!)}',
      'Maskulin oder neutral: „zu dem“ wird „zum“.',
    ),
  ];

  static String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  /// Returns a short, friendly recast of one mistake, or null.
  Correction? correct(String answer) {
    // Work sentence by sentence, so the recast repeats only the sentence that
    // needs it ("Heute habe ich viel gearbeitet."), not the whole answer.
    final sentences = RegExp(r'[^.!?]+[.!?]*').allMatches(answer).map((m) => m[0]!.trim()).where((x) => x.isNotEmpty);
    for (final (id, re, fix, why) in _rules) {
      if (_usedRules.contains(id)) continue; // never nag about the same thing twice in one call
      for (final text in sentences) {
        final m = re.firstMatch(text);
        if (m == null) continue;
        _usedRules.add(id);
        var fixed = _cap(text.replaceRange(m.start, m.end, fix(m)));
        if (!RegExp(r'[.!?]$').hasMatch(fixed)) fixed = '$fixed.';
        return Correction(fixed, why);
      }
    }
    return null;
  }

  // ───────────────────────── small talk

  T _pick<T>(List<T> l) => l[_rng.nextInt(l.length)];

  String _followup(Analysis a, List<String> scripted) {
    final pool = <String>[if (a.topic != null) ..._topics[a.topic]!.$3, ...scripted, ..._genericFollowups].where((q) => !_usedFollowups.contains(q)).toList();
    final q = pool.isEmpty ? _pick(_genericFollowups) : (a.topic != null ? pool.first : _pick(pool));
    _usedFollowups.add(q);
    return q;
  }

  /// Lena's reply in the small-talk part. [recast] is a German version of an
  /// English answer, if the app could translate it.
  String smallTalk(String answer, {required bool last, List<String> scripted = const [], String? recast}) {
    final a = analyze(answer);
    final parts = <String>[];
    if (last && (a.skipped || (a.confused && a.tokens.length <= 6))) {
      return 'Kein Problem, das war viel auf einmal. Lass uns jetzt zusammen etwas üben, Schritt für Schritt.';
    }
    if (a.skipped) {
      parts.add(_pick(['Kein Problem, wir machen ganz in Ruhe.', 'Alles gut, lass dir Zeit.']));
      parts.add('Sag einfach ein, zwei Wörter, zum Beispiel: „Mein Tag war gut.“');
      return parts.join(' ');
    }
    if (a.confused && a.tokens.length <= 6) {
      parts.add('Kein Problem, ich frage noch mal ganz einfach.');
      parts.add(_followup(a, const ['Wie war dein Tag? Gut oder schlecht?']));
      parts.add('Du kannst sagen: „Mein Tag war gut.“ oder „Ich bin müde.“');
      return parts.join(' ');
    }
    if (a.english) {
      parts.add('Ich verstehe dich! Auf Deutsch kannst du sagen:');
      parts.add(recast != null && recast.trim().isNotEmpty ? '„${recast.trim()}“' : '„Mein Tag war gut.“');
      parts.add('Versuch es ruhig auf Deutsch, auch mit Fehlern.');
      if (!last) parts.add(_followup(a, scripted));
      return parts.join(' ');
    }
    // 1) react to the mood
    final n = _learnName(answer);
    final thanks = RegExp(r'(^| )danke').hasMatch(norm(answer));
    if (n != null) {
      parts.add('Freut mich, $n!');
    } else if (a.negative) {
      parts.add(_fresh(['Oh nein, das tut mir leid.', 'Ach, das klingt anstrengend.', 'Oh je. Hoffentlich wird der Abend entspannter.', 'Das klingt nach einem langen Tag.']));
    } else if (a.positive) {
      parts.add(_fresh(['Wie schön, das freut mich!', 'Super, das klingt gut!', 'Toll!', 'Das höre ich gern!']));
    } else if (thanks && a.tokens.length <= 4) {
      parts.add('Gern geschehen!');
    } else if (a.short) {
      parts.add(_fresh(['Aha!', 'Okay!', 'Verstehe.', 'Ach so!']));
    } else {
      final noun = a.topic == null ? echoNoun(answer) : null;
      parts.add(noun != null ? _fresh(['$noun? Interessant!', 'Ah, $noun, spannend.', '$noun, okay, erzähl!']) : _fresh(['Ah, interessant.', 'Ach so, verstehe.', 'Okay, danke dir.', 'Spannend!']));
    }
    // 2) one gentle recast
    final c = correct(answer);
    if (c != null) parts.add('Kleiner Tipp: Man sagt „${c.fixed}“');
    // 3) mirror the topic, or answer Lena's own part
    final direct = _answerQuestion(answer);
    if (direct != null) {
      parts.add(direct);
    } else if (a.asksBack) {
      parts.add(_aboutLena[_aboutMe++ % _aboutLena.length]);
    } else if (a.topic != null) {
      parts.add(_pick(_topics[a.topic]!.$2));
    }
    // 4) keep it going
    if (last) {
      parts.add('Lass uns jetzt zusammen etwas üben.');
    } else if (a.short) {
      parts.add('Erzähl mir ein bisschen mehr. ${_followup(a, scripted)}');
    } else {
      final q = _followup(a, scripted);
      // Now and then she uses the learner's name, like a friend would.
      parts.add(name != null && n == null && _rng.nextInt(3) == 0 ? 'Sag mal, $name: ${q[0].toLowerCase()}${q.substring(1)}' : q);
    }
    return parts.join(' ');
  }

  // ───────────────────────── scenario role-play

  /// Should Lena give the learner a second, easier go at this turn?
  bool needsRetry(Turn t, String answer) {
    final a = analyze(answer);
    if (a.skipped || a.english || (a.confused && a.tokens.length <= 6)) return true;
    if (a.tokens.length >= 4) return false; // a real attempt, even if off-script
    final hits = t.keywords.where((k) => norm(answer).contains(norm(k).split(' ').first.substring(0, min(5, norm(k).length)))).length;
    return hits == 0;
  }

  String retryPrompt(Turn t, String answer, {String? recast}) {
    final a = analyze(answer);
    final example = (a.english && !a.confused && recast != null && recast.trim().isNotEmpty) ? recast.trim() : t.modelDe;
    if (a.confused) {
      return 'Kein Problem, ich wiederhole langsam: ${t.callerDe} Du kannst zum Beispiel sagen: „$example“';
    }
    final lead = a.english ? 'Kein Problem! Auf Deutsch:' : _pick(['Ganz in Ruhe.', 'Kein Stress, das ist schwierig.', 'Fast! Noch ein Versuch.']);
    return '$lead Du kannst zum Beispiel sagen: „$example“';
  }

  /// Reaction after a scenario answer. Scripted reactions often end with a
  /// question that the next scripted line then ignores ("Haben Sie Fieber?"
  /// followed by "Haben Sie Fieber oder Husten?"), so that trailing question
  /// is dropped whenever another line follows.
  String scenarioReaction(Turn t, String answer, {required bool more, bool retried = false}) {
    final a = analyze(answer);
    final parts = <String>[];
    if (retried && !a.skipped) parts.add(_pick(['Genau, sehr gut!', 'Super, viel besser!', 'Ja, perfekt!']));
    final n = _learnName(answer);
    if (n != null) parts.add('Danke, $n.');
    var r = t.reactionDe.trim();
    if (more) r = stripTrailingQuestion(r);
    if (r.isEmpty) r = _pick(['Alles klar.', 'Gut, danke.', 'Verstehe.']);
    parts.add(r);
    final c = a.skipped ? null : correct(answer);
    if (c != null) parts.add('(Kleiner Tipp: „${c.fixed}“)');
    return parts.join(' ');
  }

  static String stripTrailingQuestion(String s) {
    final sentences = RegExp(r'[^.!?]+[.!?]+').allMatches(s).map((m) => m[0]!.trim()).toList();
    if (sentences.isEmpty) return s;
    while (sentences.isNotEmpty && sentences.last.endsWith('?')) {
      sentences.removeLast();
    }
    return sentences.join(' ');
  }
}

class Analysis {
  final List<String> tokens;
  final bool skipped, english, confused, short, positive, negative, asksBack;
  final String? topic;
  const Analysis({
    required this.tokens,
    required this.skipped,
    required this.english,
    required this.confused,
    required this.short,
    required this.positive,
    required this.negative,
    required this.asksBack,
    required this.topic,
  });
}

class Correction {
  final String fixed, why;
  const Correction(this.fixed, this.why);
}
