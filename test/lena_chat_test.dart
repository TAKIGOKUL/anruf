// A test chat with Lena, played by a beginner learner.
//
// It loads the real small-talk and B1 scenario files, then replays the same
// learner answers through the OLD fallback (what the app did without the
// offline language model) and the NEW responder in lib/lena.dart, and prints
// both transcripts. Run with:
//   flutter test test/lena_chat_test.dart --reporter expanded
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:anruf/lena.dart';
import 'package:anruf/models.dart';
import 'package:flutter_test/flutter_test.dart';

const smallTalkAnswers = ['Gut. Heute ich habe viel gearbeitet.', 'Ich bin müde. Und du?'];
// One answer per scenario turn. A null entry in retries means no second try.
const scenarioAnswers = [
  'Ich bin krank. Ich möchte ein Termin.',
  'ja fieber',
  "Sorry, I don't understand.",
  'Nein, morgen ich muss arbeiten.',
  'Mein Name ist Alex.',
];
const retryAnswers = {2: 'Ich komme zum ersten Mal.'};

void main() {
  late SmallTalk st;
  late Scenario sc;
  setUpAll(() {
    st = SmallTalk.fromJson(jsonDecode(File('assets/scenarios/smalltalk.json').readAsStringSync()));
    final b1 = jsonDecode(File('assets/scenarios/b1.json').readAsStringSync()) as List;
    sc = Scenario.fromJson(b1.first);
  });

  String pick(List<String>? l, Random r, String fb) => (l == null || l.isEmpty) ? fb : l[r.nextInt(l.length)];

  List<String> oldChat() {
    final rng = Random(3), out = <String>[];
    final opener = st.openers['B1']!.first;
    out.add('Lena: ${opener.de}');
    for (var r = 0; r < 2; r++) {
      out.add('You:  ${smallTalkAnswers[r]}');
      final last = r == 1;
      out.add(
        'Lena: ${last ? '${pick(st.reactions['positive'], rng, 'Schön!')} Lass uns jetzt zusammen etwas üben.' : '${pick(st.reactions['neutral'], rng, 'Verstehe.')} ${opener.followups[r % opener.followups.length]}'}',
      );
    }
    out.add('Lena: ${sc.introDe}');
    for (var i = 0; i < sc.turns.length; i++) {
      final t = sc.turns[i];
      out.add('Lena: ${t.callerDe}');
      out.add('You:  ${scenarioAnswers[i]}');
      out.add('Lena: ${t.reactionDe}');
    }
    return out;
  }

  List<String> newChat() {
    final lena = Lena(Random(3)), out = <String>[];
    final opener = st.openers['B1']!.first;
    out.add('Lena: ${opener.de}');
    for (var r = 0; r < 2; r++) {
      out.add('You:  ${smallTalkAnswers[r]}');
      out.add('Lena: ${lena.smallTalk(smallTalkAnswers[r], last: r == 1, scripted: opener.followups)}');
    }
    out.add('Lena: ${sc.introDe}');
    for (var i = 0; i < sc.turns.length; i++) {
      final t = sc.turns[i];
      out.add('Lena: ${t.callerDe}');
      var answer = scenarioAnswers[i];
      out.add('You:  $answer');
      var retried = false;
      if (lena.needsRetry(t, answer) && retryAnswers[i] != null) {
        out.add('Lena: ${lena.retryPrompt(t, answer)}');
        answer = retryAnswers[i]!;
        out.add('You:  $answer');
        retried = true;
      }
      out.add('Lena: ${lena.scenarioReaction(t, answer, more: i < sc.turns.length - 1, retried: retried)}');
    }
    return out;
  }

  test('print old vs new beginner chat', () {
    final o = oldChat(), n = newChat();
    // ignore: avoid_print
    print('===== OLD (scripted fallback) =====\n${o.join('\n')}\n\n===== NEW (lib/lena.dart) =====\n${n.join('\n')}');
    expect(n.length, greaterThan(o.length - 1));
  });

  group('Lena responder', () {
    test('recasts verb position, sein-perfect, accusative, mir ist', () {
      Lena l() => Lena(Random(1));
      expect(l().correct('Gut. Heute ich habe viel gearbeitet.')!.fixed, 'Heute habe ich viel gearbeitet.');
      expect(l().correct('Ich habe nach Hause gegangen')!.fixed, 'Ich bin nach Hause gegangen.');
      expect(l().correct('Ich möchte ein Kaffee')!.fixed, 'Ich möchte einen Kaffee.');
      expect(l().correct('Ich bin kalt')!.fixed, 'Mir ist kalt.');
      expect(l().correct('Ich habe 25 Jahre')!.fixed, 'Ich bin 25 Jahre alt.');
      expect(l().correct('Nein, morgen ich muss arbeiten.')!.fixed, 'Nein, morgen muss ich arbeiten.');
    });

    test('does not repeat the same correction in one call', () {
      final l = Lena(Random(1));
      expect(l.correct('Heute ich habe gekocht.'), isNotNull);
      expect(l.correct('Gestern ich war müde.'), isNull);
    });

    test('answers when asked back and reacts to mood', () {
      final l = Lena(Random(1));
      final r = l.smallTalk('Ich bin müde. Und du?', last: false);
      expect(r, contains(RegExp('tut mir leid|anstrengend|Oh je')));
      expect(r, contains(RegExp('Mir geht es|Bei mir|Ich bin|Ich war')));
    });

    test('English and skipped answers get help, not praise', () {
      final l = Lena(Random(1));
      expect(Lena.analyze("I don't know, I was at work").english, isTrue);
      expect(l.smallTalk('I was at work today', last: false, recast: 'Ich war heute bei der Arbeit.'), contains('Ich war heute bei der Arbeit.'));
      expect(l.smallTalk('…', last: false), contains('lass dir Zeit').or(contains('in Ruhe')));
    });

    test('drops a trailing question that the next scripted line repeats', () {
      expect(Lena.stripTrailingQuestion('Oh, das tut mir leid. Haben Sie auch Fieber?'), 'Oh, das tut mir leid.');
      expect(Lena.stripTrailingQuestion('Haben Sie Fieber?'), '');
    });

    test('scenario retry only for empty, English or off-target answers', () {
      final t = Turn.fromJson({
        'caller_de': 'Haben Sie Fieber?',
        'model_answer_de': 'Ja, ich habe leichtes Fieber.',
        'reaction_de': 'Gut.',
        'keywords': ['Fieber', 'Husten'],
      });
      final l = Lena(Random(1));
      expect(l.needsRetry(t, 'ja fieber'), isFalse);
      expect(l.needsRetry(t, 'ja'), isTrue);
      expect(l.needsRetry(t, 'yes I have fever'), isTrue);
      expect(l.needsRetry(t, 'Ich habe seit gestern Kopfschmerzen.'), isFalse);
      expect(l.needsRetry(t, "Sorry, I don't understand."), isTrue);
      expect(l.needsRetry(t, 'Wie bitte?'), isTrue);
    });
  });

  test('new recasts: verb at the end after weil, no zu after modal verbs, zur/zum', () {
    expect(Lena().correct('Ich bin müde, weil ich habe viel gearbeitet.')!.fixed, contains('weil ich viel gearbeitet habe'));
    expect(Lena().correct('Ich möchte zu lernen.')!.fixed, 'Ich möchte lernen.');
    expect(Lena().correct('Ich will zu Hause bleiben.'), isNull);
    expect(Lena().correct('Morgen gehe ich zu Arbeit.')!.fixed, contains('zur Arbeit'));
    expect(Lena().correct('Ich gehe zu Arzt.')!.fixed, contains('zum Arzt'));
  });

  test('Lena answers direct questions about herself and echoes what you mention', () {
    final l = Lena(Random(1));
    expect(l.smallTalk('Gut. Woher kommst du?', last: false), contains('Berlin'));
    expect(Lena.echoNoun('Ich habe heute eine Pizza gegessen.'), 'Pizza');
    expect(Lena.echoNoun('Heute ich bin müde.'), isNull);
    final reply = Lena(Random(2)).smallTalk('Ich habe mit meiner Katze gespielt.', last: false);
    expect(reply, contains('Katze'));
  });

  test('Lena does not repeat the same reaction in one call', () {
    final l = Lena(Random(3));
    final seen = <String>{};
    for (var i = 0; i < 3; i++) {
      final r = l.smallTalk('Mein Tag war super.', last: false);
      seen.add(r.split('!').first);
    }
    expect(seen.length, 3);
  });
}

extension on Matcher {
  Matcher or(Matcher other) => anyOf(this, other);
}
