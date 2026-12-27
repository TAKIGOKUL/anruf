import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../brain.dart';
import '../data.dart';
import '../lena.dart';
import '../lena_avatar.dart';
import '../models.dart';
import '../natural_voice.dart';
import '../services.dart';
import '../ui.dart';
import '../i18n.dart';

// ───────────────────────── Incoming call (ringing) ─────────────────────────

class IncomingCallScreen extends StatefulWidget {
  const IncomingCallScreen({super.key});
  @override
  State<IncomingCallScreen> createState() => _IncomingCallScreenState();
}

class _IncomingCallScreenState extends State<IncomingCallScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();
  Timer? _buzz;

  @override
  void initState() {
    super.initState();
    _buzz = Timer.periodic(const Duration(milliseconds: 1500), (_) => HapticFeedback.heavyImpact());
  }

  @override
  void dispose() {
    _buzz?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  void _stopRinging() {
    _buzz?.cancel();
    CallAlarm.i.schedule(); // dismisses the ringing notification and re-arms tomorrow's call
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(colors: [Color(0xFF2B1F18), C.bg], begin: Alignment.topCenter, end: Alignment.bottomCenter),
          ),
          child: SafeArea(
            child: Column(children: [
              const SizedBox(height: 70),
              Text(L('Eingehender Anruf', 'Incoming call'), style: TextStyle(color: C.muted, letterSpacing: 1.2)),
              const SizedBox(height: 40),
              AnimatedBuilder(
                animation: _pulse,
                builder: (_, child) => Stack(alignment: Alignment.center, children: [
                  for (final d in [0.0, 0.5])
                    Opacity(
                      opacity: (1 - ((_pulse.value + d) % 1)).clamp(0, 1) * 0.5,
                      child: Container(
                        width: 120 + 100 * ((_pulse.value + d) % 1),
                        height: 120 + 100 * ((_pulse.value + d) % 1),
                        decoration: const BoxDecoration(shape: BoxShape.circle, color: C.amber),
                      ),
                    ),
                  child!,
                ]),
                child: const LenaAvatar(size: 124),
              ),
              const SizedBox(height: 36),
              Text('Lena', style: Theme.of(context).textTheme.headlineLarge),
              const SizedBox(height: 6),
              Text(L('Dein Deutschtraining · ${Store.i.level}', 'Your German practice · ${Store.i.level}'), style: const TextStyle(color: C.muted)),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.fromLTRB(48, 0, 48, 60),
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  _RoundButton(
                    color: C.red,
                    icon: Icons.call_end,
                    label: L('Ablehnen', 'Decline'),
                    onTap: () {
                      _stopRinging();
                      Navigator.pop(context);
                    },
                  ),
                  _RoundButton(
                    color: C.green,
                    icon: Icons.call,
                    label: L('Annehmen', 'Answer'),
                    onTap: () {
                      _stopRinging();
                      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const CallScreen()));
                    },
                  ),
                ]),
              ),
            ]),
          ),
        ),
      );
}

class _RoundButton extends StatelessWidget {
  final Color color;
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final double size;
  const _RoundButton({required this.color, required this.icon, required this.label, this.onTap, this.size = 72});
  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        Material(
          color: color,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(width: size, height: size, child: Icon(icon, color: Colors.white, size: size * 0.42)),
          ),
        ),
        const SizedBox(height: 8),
        Text(label, style: const TextStyle(color: C.muted, fontSize: 12)),
      ]);
}

// ───────────────────────── The call ─────────────────────────

enum Phase { connecting, lena, thinking, yourTurn, listening, ended }

class _Line {
  final bool lena;
  final String de;
  String? en;
  final MatchResult? match;
  _Line({required this.lena, required this.de, this.en, this.match});
}

class _Answer {
  final String de;
  final double score;
  const _Answer(this.de, this.score);
}

class CallScreen extends StatefulWidget {
  const CallScreen({super.key});
  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  final _rng = Random();
  late final _lena = Lena(_rng);
  final _lines = <_Line>[];
  final _scroll = ScrollController();
  final _enCtl = TextEditingController();
  final _deCtl = TextEditingController();
  final _start = DateTime.now();
  final _watch = Stopwatch()..start();

  Phase _phase = Phase.connecting;
  bool _paused = false, _ended = false, _interrupted = false;
  bool _showEn = Store.i.showEnglish;
  Completer<void>? _resume;
  Completer<_Answer>? _answer;
  String _currentLena = '';

  Scenario? _scenario;
  String _level = Store.i.level;
  String _hintEn = '', _modelDe = '', _modelEn = '', _tip = '';
  bool _showHint = false;
  bool _translating = false;
  String _heard = '';
  MatchResult? _result;
  int _tries = 0, _attempts = 0, _turnsDone = 0, _turnsTotal = 0;
  final _scores = <double>[];
  final _seenWords = <int>{}, _spokenWords = <int>{};
  bool _usedBrain = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  @override
  void dispose() {
    _ended = true;
    Voice.i.stop();
    Voice.i.cancelListening();
    Brain.i.unload();
    super.dispose();
  }

  // ── flow helpers

  Future<void> _waitIfPaused() async {
    while (_paused && !_ended) {
      _resume ??= Completer<void>();
      await _resume!.future;
    }
  }

  /// Lena says a line (re-says it after a pause interrupted it).
  Future<void> _say(String de, {String? en, bool slow = false}) async {
    if (_ended || de.trim().isEmpty) return;
    await _waitIfPaused();
    final line = _Line(lena: true, de: de, en: en);
    setState(() {
      _lines.add(line);
      _phase = Phase.lena;
      _currentLena = de;
    });
    _seenWords.addAll(Content.i.index.find(de));
    _scrollDown();
    if (en == null) Translator.i.toEnglish(de).then((t) => mounted ? setState(() => line.en = t) : null);
    while (!_ended) {
      await _waitIfPaused();
      if (_ended) return;
      _interrupted = false;
      await Voice.i.say(de, speed: slow ? Store.i.speed * 0.75 : null);
      if (!_interrupted) break;
    }
    // A short breath after each line, so a beginner can take it in before replying.
    if (!_ended) await Future.delayed(const Duration(milliseconds: 350));
  }

  /// Lena says her last line again, about a quarter slower.
  void _repeatSlow() {
    if (_currentLena.isEmpty) return;
    Voice.i.say(_currentLena, speed: Store.i.speed * 0.7);
  }

  /// German version of an English answer, for Lena to model back (null if
  /// the answer is not English or the translator is not available).
  Future<String?> _recastIfEnglish(String answer) async {
    if (!Lena.analyze(answer).english) return null;
    try {
      if (!await Translator.i.ready()) return null;
      return await Translator.i.toGerman(answer).timeout(const Duration(seconds: 3));
    } catch (_) {
      return null;
    }
  }

  Future<String?> _think(Future<String?> Function() f) async {
    if (!Brain.i.available) return null;
    setState(() => _phase = Phase.thinking);
    final r = await f();
    if (r != null) _usedBrain = true;
    await _waitIfPaused();
    return r;
  }

  Future<_Answer?> _awaitAnswer({String hintEn = '', String modelDe = '', String modelEn = '', String tip = '', bool retry = false}) async {
    if (_ended) return null;
    _answer = Completer<_Answer>();
    setState(() {
      _phase = Phase.yourTurn;
      _hintEn = hintEn;
      _modelDe = modelDe;
      _modelEn = modelEn;
      _tip = tip;
      _showHint = false;
      _enCtl.clear();
      _deCtl.clear();
      _heard = '';
      _result = null;
      _tries = 0;
    });
    _scrollDown();
    final a = await _answer!.future;
    if (_ended) return null;
    if (retry && _scores.isNotEmpty) {
      _scores[_scores.length - 1] = max(_scores.last, a.score); // a second go replaces the first, same turn
    } else {
      _scores.add(a.score);
      _turnsDone++;
    }
    return a;
  }

  String _pick(List<String>? l, String fallback) => (l == null || l.isEmpty) ? fallback : l[_rng.nextInt(l.length)];

  // ── the script

  Future<void> _run() async {
    _scenario = Curriculum.pick();
    _level = _scenario?.level ?? Store.i.level;
    Brain.i.warmUp(); // load the offline model while Lena says hello
    if (Voice.i.useNatural) NaturalVoice.i.warmUp(); // load Supertonic before the first sentence
    final st = Content.i.smallTalk;
    final openers = st.openers[Store.i.level]?.isNotEmpty == true ? st.openers[Store.i.level]! : SmallTalk.fallback.openers['B1']!;
    final opener = openers[_rng.nextInt(openers.length)];
    final smallTalkRounds = _scenario == null ? 4 : 2;
    _turnsTotal = smallTalkRounds + (_scenario?.turns.length ?? 0);

    await Future.delayed(const Duration(milliseconds: 600));
    // 1) Small talk: "Wie war dein Tag?"
    var asked = opener.de;
    await _say(opener.de, en: opener.en);
    for (var r = 0; r < smallTalkRounds && !_ended; r++) {
      final a = await _awaitAnswer(
        hintEn: r == 0 ? 'Tell Lena how your day was: what you did, how you felt.' : 'Answer Lena\'s question in one or two sentences.',
      );
      if (a == null) return;
      final last = r == smallTalkRounds - 1;
      final smart = await _think(() => Brain.i.chat(level: Store.i.level, asked: asked, answer: a.de, lastRound: last));
      // Without the offline model, Lena still reacts to what was said:
      // mood, topic, a question back, one gentle correction, a fitting follow-up.
      final reply = smart ?? _lena.smallTalk(a.de, last: last, scripted: opener.followups, recast: await _recastIfEnglish(a.de));
      await _say(reply);
      asked = reply;
    }

    // 2) Scenario role-play
    final sc = _scenario;
    if (sc != null && !_ended) {
      await _say(sc.introDe, en: sc.introEn.isEmpty ? null : sc.introEn);
      for (final t in sc.turns) {
        if (_ended) return;
        _seenWords.addAll(t.keywords.expand((k) => Content.i.index.find(k)));
        await _say(t.callerDe, en: t.callerEn);
        var a = await _awaitAnswer(hintEn: t.hintEn, modelDe: t.modelDe, modelEn: t.modelEn, tip: t.tip);
        if (a == null) return;
        final answer = a.de;
        final smart = await _think(() => Brain.i.react(
              level: sc.level,
              role: sc.roleEn.isNotEmpty ? sc.roleEn : sc.role,
              asked: t.callerDe,
              answer: answer,
              freeSpeech: _enCtl.text.trim().isEmpty,
            ));
        if (smart != null) {
          await _say(smart);
          continue;
        }
        // Off-target, English or "Wie bitte?": one easier second go, said slowly.
        var retried = false;
        if (_lena.needsRetry(t, a.de)) {
          await _say(_lena.retryPrompt(t, a.de, recast: await _recastIfEnglish(a.de)), slow: true);
          final b = await _awaitAnswer(hintEn: t.hintEn, modelDe: t.modelDe, modelEn: t.modelEn, tip: t.tip, retry: true);
          if (b == null) return;
          a = b;
          retried = true;
        }
        await _say(_lena.scenarioReaction(t, a.de, more: !identical(t, sc.turns.last), retried: retried));
      }
      await _say(sc.outroDe, en: sc.outroEn.isEmpty ? null : sc.outroEn);
    }

    // 3) Goodbye
    final bye = st.goodbyes[Store.i.level] ?? SmallTalk.fallback.goodbyes['B1']!;
    await _say(_pick(bye, 'Tschüss, bis zum nächsten Anruf!'));
    if (!_ended) _finish(completed: true);
  }

  // ── learner actions

  Future<void> _translate() async {
    final en = _enCtl.text.trim();
    if (en.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() => _translating = true);
    try {
      _deCtl.text = await Translator.i.toGerman(en);
    } catch (e) {
      _snack(L('Übersetzung nicht möglich: $e', 'Couldn\'t translate: $e'));
    }
    if (mounted) setState(() => _translating = false);
  }

  Future<void> _speak() async {
    if (_phase == Phase.listening) {
      await Voice.i.stopListening();
      return;
    }
    FocusScope.of(context).unfocus();
    if (!await Voice.i.ensureMic()) {
      _snack(L('Mikrofon oder deutsche Spracherkennung nicht verfügbar.', 'Microphone or German speech recognition not available.'));
      return;
    }
    setState(() {
      _phase = Phase.listening;
      _heard = '';
      _result = null;
    });
    final heard = await Voice.i.listen(onPartial: (t) => mounted ? setState(() => _heard = t) : null);
    if (!mounted || _ended || _paused) return;
    _attempts++;
    _tries++;
    final target = _deCtl.text.trim();
    if (target.isEmpty) {
      // Free speech: any clearly recognised German sentence counts.
      final ok = Verifier.tokens(heard).isNotEmpty; // "gut" is a fine beginner answer
      setState(() {
        _heard = heard;
        _phase = Phase.yourTurn;
      });
      if (ok) {
        _accept(heard, 1.0, null);
      } else {
        _snack(L('Ich habe dich nicht verstanden. Noch einmal, bitte!', 'I didn\'t catch that. Once more, please!'));
      }
      return;
    }
    final r = Verifier.compare(target, heard);
    setState(() {
      _heard = heard;
      _result = r;
      _phase = Phase.yourTurn;
    });
    if (r.passed) {
      HapticFeedback.mediumImpact();
      _accept(target, r.score, r);
    }
  }

  void _accept(String de, double score, MatchResult? r) {
    _spokenWords.addAll(Content.i.index.find(de));
    setState(() => _lines.add(_Line(lena: false, de: de, en: _enCtl.text.trim().isEmpty ? null : _enCtl.text.trim(), match: r)));
    _scrollDown();
    _answer?.complete(_Answer(de, score));
  }

  /// A typed answer, for when speaking is not possible (on a call, in public,
  /// or the recogniser keeps mishearing).
  void _sendTyped() {
    final de = _deCtl.text.trim();
    if (de.isEmpty) return;
    FocusScope.of(context).unfocus();
    _attempts++;
    _accept(de, 0.7, null);
  }

  void _skip() {
    final de = _deCtl.text.trim().isNotEmpty ? _deCtl.text.trim() : _modelDe;
    _accept(de.isEmpty ? '…' : de, _result?.score ?? 0, _result);
  }

  void _togglePause() {
    setState(() => _paused = !_paused);
    if (_paused) {
      _watch.stop();
      _interrupted = true;
      Voice.i.stop();
      if (_phase == Phase.listening) {
        Voice.i.cancelListening();
        _phase = Phase.yourTurn;
      }
    } else {
      _watch.start();
      _resume?.complete();
      _resume = null;
    }
  }

  Future<void> _hangUp() async {
    if (_ended) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: C.surface,
        title: Text(L('Auflegen?', 'Hang up?')),
        content: Text(_turnsDone < _turnsTotal ? L('Der Anruf ist noch nicht fertig. Dein Fortschritt bis hier wird gespeichert.', 'The call isn\'t finished yet. Your progress so far will be saved.') : L('Anruf beenden.', 'End the call.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(L('Weiter telefonieren', 'Keep talking'))),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: C.red), onPressed: () => Navigator.pop(c, true), child: Text(L('Auflegen', 'Hang up'))),
        ],
      ),
    );
    if (ok == true) _finish(completed: false);
  }

  Future<void> _finish({required bool completed}) async {
    if (_ended) return;
    _ended = true;
    _watch.stop();
    _resume?.complete();
    if (_answer != null && !_answer!.isCompleted) _answer!.complete(const _Answer('', 0));
    await Voice.i.stop();
    await Voice.i.cancelListening();
    final before = Store.i.learnedCount();
    Store.i.markSeen(_seenWords);
    Store.i.markSpoken(_spokenWords);
    final acc = _scores.isEmpty ? 0.0 : _scores.reduce((a, b) => a + b) / _scores.length;
    final rec = CallRecord(
      start: _start,
      seconds: _watch.elapsed.inSeconds,
      level: _level,
      scenarioId: _scenario?.id ?? 'smalltalk',
      scenarioTitle: _scenario?.titleDe ?? 'Smalltalk',
      category: _scenario?.category ?? 'smalltalk',
      turnsDone: _turnsDone,
      turnsTotal: _turnsTotal,
      attempts: _attempts,
      accuracy: acc,
      wordIds: {..._seenWords, ..._spokenWords}.toList(),
      completed: completed || (_turnsTotal > 0 && _turnsDone >= _turnsTotal),
    );
    if (_turnsDone > 0) Store.i.addCall(rec);
    if (!mounted) return;
    setState(() => _phase = Phase.ended);
    await showModalBottomSheet(
      context: context,
      backgroundColor: C.surface,
      isDismissible: false,
      builder: (_) => _Summary(rec: rec, newWords: Store.i.learnedCount() - before, usedBrain: _usedBrain),
    );
    // After every call the learner lands on Progress to see what changed.
    homeTab.value = 2;
    CallAlarm.i.scheduleVocab(); // the reminder's word count changed
    if (mounted) Navigator.pop(context);
  }

  // ── notes

  Future<void> _addNote({String? quoteDe, String? quoteEn}) async {
    final wasPaused = _paused;
    if (!wasPaused) _togglePause();
    final ctl = TextEditingController();
    final text = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: C.surface,
      builder: (c) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(c).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Label(L('Notiz · Anruf pausiert', 'Note · call paused')),
          if (quoteDe != null) ...[
            const SizedBox(height: 10),
            Text('„$quoteDe“', style: const TextStyle(fontStyle: FontStyle.italic)),
            if (quoteEn != null) Text(quoteEn, style: const TextStyle(color: C.muted, fontSize: 13)),
          ],
          const SizedBox(height: 12),
          TextField(controller: ctl, autofocus: true, minLines: 3, maxLines: 6, decoration: InputDecoration(hintText: L('Was willst du dir merken?', 'What do you want to remember?'))),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton(onPressed: () => Navigator.pop(c, ctl.text), child: Text(L('Speichern', 'Save'))),
          ),
        ]),
      ),
    );
    if (text != null && (text.trim().isNotEmpty || quoteDe != null)) {
      Store.i.addNote(Note(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        created: DateTime.now(),
        text: text.trim(),
        source: _scenario?.titleDe ?? 'Smalltalk',
        quoteDe: quoteDe,
        quoteEn: quoteEn,
      ));
      _snack(L('Notiz gespeichert', 'Note saved'));
    }
    if (!wasPaused && _paused && mounted) _togglePause();
  }

  // ── speed

  void _speedSheet() => showModalBottomSheet(
        context: context,
        backgroundColor: C.surface,
        builder: (c) => StatefulBuilder(
          builder: (c, set) => Padding(
            padding: const EdgeInsets.all(22),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Label(L('Sprechtempo', 'Speaking speed')),
                const Spacer(),
                Text('${Store.i.speed.toStringAsFixed(2)}×', style: const TextStyle(fontWeight: FontWeight.w700, color: C.amber)),
              ]),
              Slider(
                value: Store.i.speed,
                min: 0.5,
                max: 1.5,
                divisions: 20,
                onChanged: (v) => set(() => Store.i.update(() => Store.i.speed = v)),
              ),
              Wrap(spacing: 8, children: [
                for (final v in [0.6, 0.8, 1.0, 1.2])
                  ChoiceChip(
                    label: Text('$v×'),
                    selected: (Store.i.speed - v).abs() < 0.01,
                    onSelected: (_) => set(() => Store.i.update(() => Store.i.speed = v)),
                  ),
              ]),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                icon: const Icon(Icons.replay),
                label: Text(L('Letzten Satz wiederholen', 'Repeat last line')),
                onPressed: _currentLena.isEmpty ? null : () => Voice.i.say(_currentLena),
              ),
            ]),
          ),
        ),
      ).then((_) => setState(() {}));

  void _snack(String s) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));

  void _scrollDown() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent + 200, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      });

  // ── UI

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: _ended,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _hangUp();
        },
        child: Scaffold(
          body: SafeArea(
            child: Column(children: [
              _header(),
              Expanded(
                child: Stack(children: [
                  ListView(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    children: [
                      for (final l in _lines) _bubble(l),
                      if (_phase == Phase.thinking) _typing(),
                    ],
                  ),
                  if (_paused) _pausedOverlay(),
                ]),
              ),
              if (!_paused && (_phase == Phase.yourTurn || _phase == Phase.listening)) _composer(),
              _controls(),
            ]),
          ),
        ),
      );

  Widget _header() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
        child: Row(children: [
          ValueListenableBuilder(
            valueListenable: Voice.i.speaking,
            builder: (_, speaking, _) => LenaAvatar(
              size: 58,
              mood: speaking
                  ? LenaMood.talking
                  : switch (_phase) {
                      Phase.listening => LenaMood.listening,
                      Phase.thinking => LenaMood.thinking,
                      _ => LenaMood.idle,
                    },
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_scenario == null ? 'Lena' : 'Lena · ${_scenario!.titleDe}',
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16), maxLines: 1, overflow: TextOverflow.ellipsis),
              // Only this line ticks every second, not the whole call screen.
              _EverySecond(
                (_) => Text(
                  '${fmtDuration(_watch.elapsed.inSeconds)} · ${_paused ? L('pausiert', 'paused') : _phaseLabel()}${Brain.i.available ? L(' · KI offline', ' · offline AI') : ''}',
                  style: const TextStyle(color: C.muted, fontSize: 12.5),
                ),
              ),
            ]),
          ),
          LevelChip(_level, small: true),
        ]),
      );

  String _phaseLabel() => switch (_phase) {
        Phase.connecting => 'verbinde…',
        Phase.lena => L('Lena spricht', 'Lena is speaking'),
        Phase.thinking => L('Lena denkt nach…', 'Lena is thinking…'),
        Phase.yourTurn => L('Du bist dran', 'Your turn'),
        Phase.listening => L('Ich höre zu…', 'Listening…'),
        Phase.ended => 'beendet',
      };

  Widget _bubble(_Line l) {
    final align = l.lena ? CrossAxisAlignment.start : CrossAxisAlignment.end;
    final color = l.lena ? C.surface2 : C.blue.withValues(alpha: 0.18);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(crossAxisAlignment: align, children: [
        GestureDetector(
          onTap: () => Voice.i.say(l.de),
          onLongPress: () => _addNote(quoteDe: l.de, quoteEn: l.en),
          child: Container(
            constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(18),
                topRight: const Radius.circular(18),
                bottomLeft: Radius.circular(l.lena ? 4 : 18),
                bottomRight: Radius.circular(l.lena ? 18 : 4),
              ),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(l.de, style: const TextStyle(fontSize: 16, height: 1.35)),
              if (_showEn && l.en != null && l.en!.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(l.en!, style: const TextStyle(color: C.muted, fontSize: 13)),
              ],
              if (l.match != null) ...[
                const SizedBox(height: 4),
                Text(L('Aussprache ${(l.match!.score * 100).round()} %', 'Pronunciation ${(l.match!.score * 100).round()} %'),
                    style: TextStyle(color: l.match!.passed ? C.green : C.amber, fontSize: 12, fontWeight: FontWeight.w600)),
              ],
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _typing() => Padding(
        padding: EdgeInsets.only(bottom: 10),
        child: Row(children: [
          SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: C.amber)),
          SizedBox(width: 10),
          Text(L('Lena denkt nach…', 'Lena is thinking…'), style: TextStyle(color: C.muted)),
        ]),
      );

  Widget _pausedOverlay() => Positioned.fill(
        child: Container(
          color: C.bg.withValues(alpha: 0.88),
          alignment: Alignment.center,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.pause_circle_outline, size: 64, color: C.amber),
            const SizedBox(height: 10),
            Text(L('Anruf pausiert', 'Call paused'), style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 6),
            Text(L('Lass dir Zeit. Mach dir Notizen.', 'Take your time. Make some notes.'), style: TextStyle(color: C.muted)),
            const SizedBox(height: 20),
            Row(mainAxisSize: MainAxisSize.min, children: [
              OutlinedButton.icon(onPressed: () => _addNote(), icon: const Icon(Icons.edit_note), label: Text(L('Notiz', 'Note'))),
              const SizedBox(width: 12),
              FilledButton.icon(onPressed: _togglePause, icon: const Icon(Icons.play_arrow), label: Text(L('Fortsetzen', 'Resume'))),
            ]),
          ]),
        ),
      );

  Widget _composer() {
    final listening = _phase == Phase.listening;
    final r = _result;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      decoration: const BoxDecoration(color: C.surface, borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (_hintEn.isNotEmpty || _modelDe.isNotEmpty)
          InkWell(
            onTap: () => setState(() => _showHint = !_showHint),
            child: Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Icon(Icons.lightbulb_outline, size: 16, color: C.amber),
                  const SizedBox(width: 6),
                  Expanded(child: Text(_hintEn.isEmpty ? L('Hilfe anzeigen', 'Show help') : _hintEn, style: const TextStyle(color: C.muted, fontSize: 13))),
                  if (_modelDe.isNotEmpty) Icon(_showHint ? Icons.expand_less : Icons.expand_more, size: 18, color: C.muted),
                ]),
                if (_showHint && _modelDe.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(L('Beispiel: $_modelDe', 'Example: $_modelDe'), style: const TextStyle(fontSize: 14)),
                        if (_modelEn.isNotEmpty) Text(_modelEn, style: const TextStyle(color: C.muted, fontSize: 12)),
                        if (_tip.isNotEmpty) Text('💡 $_tip', style: const TextStyle(color: C.amber, fontSize: 12)),
                      ]),
                    ),
                    IconButton(icon: const Icon(Icons.volume_up, size: 20), onPressed: () => Voice.i.say(_modelDe)),
                    IconButton(
                      icon: const Icon(Icons.north_west, size: 20),
                      tooltip: L('Übernehmen', 'Use this'),
                      onPressed: () => setState(() => _deCtl.text = _modelDe),
                    ),
                  ]),
                ],
              ]),
            ),
          ),
        Row(children: [
          Expanded(
            child: TextField(
              controller: _enCtl,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _translate(),
              decoration: InputDecoration(hintText: L('Auf Englisch tippen…', 'Type in English…'), isDense: true),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filledTonal(
            onPressed: _translating ? null : _translate,
            icon: _translating ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.translate),
          ),
        ]),
        const SizedBox(height: 8),
        TextField(
          controller: _deCtl,
          minLines: 1,
          maxLines: 3,
          onChanged: (_) => setState(() => _result = null),
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
          decoration: InputDecoration(
            hintText: L('Deutsch tippen und senden, oder frei sprechen', 'Type German and send, or just speak'),
            isDense: true,
            suffixIcon: _deCtl.text.isEmpty
                ? null
                : Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(icon: const Icon(Icons.volume_up, size: 20), onPressed: () => Voice.i.say(_deCtl.text)),
                    IconButton(
                      icon: const Icon(Icons.send, size: 20, color: C.amber),
                      tooltip: L('Ohne Sprechen senden', 'Send without speaking'),
                      onPressed: listening ? null : _sendTyped,
                    ),
                  ]),
          ),
        ),
        if (listening || _heard.isNotEmpty || r != null) ...[
          const SizedBox(height: 8),
          if (r != null)
            Wrap(spacing: 5, runSpacing: 2, children: [
              for (var k = 0; k < r.targetWords.length; k++)
                Text(r.targetWords[k], style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: r.targetHits[k] ? C.green : C.red)),
            ]),
          Text(
            listening ? (_heard.isEmpty ? L('Sprich jetzt…', 'Speak now…') : _heard) : L('Gehört: ', 'Heard: ') + (_heard.isEmpty ? '—' : _heard),
            style: const TextStyle(color: C.muted, fontSize: 13, fontStyle: FontStyle.italic),
          ),
          if (r != null && !r.passed)
            Text(L('${(r.score * 100).round()} %: rot markierte Wörter noch einmal deutlich sagen.', '${(r.score * 100).round()} %: say the words in red again, clearly.'), style: const TextStyle(color: C.amber, fontSize: 12.5)),
        ],
        const SizedBox(height: 10),
        Row(children: [
          if (_tries >= 2)
            TextButton(onPressed: _skip, child: Text(L('Weiter', 'Next'), style: TextStyle(color: C.muted)))
          else
            const SizedBox(width: 64),
          const Spacer(),
          GestureDetector(
            onTap: _speak,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
              decoration: BoxDecoration(color: listening ? C.red : C.amber, borderRadius: BorderRadius.circular(99)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(listening ? Icons.stop : Icons.mic, color: C.bg),
                const SizedBox(width: 8),
                Text(listening ? L('Fertig', 'Done') : (_deCtl.text.isEmpty ? L('Frei sprechen', 'Speak freely') : L('Laut sagen', 'Say it aloud')),
                    style: const TextStyle(color: C.bg, fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
          const Spacer(),
          SizedBox(
            width: 64,
            child: InkWell(
              onTap: listening ? null : _repeatSlow,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 4),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.replay, size: 20, color: C.muted),
                  Text(L('Langsam', 'Slower'), style: TextStyle(color: C.muted, fontSize: 11)),
                ]),
              ),
            ),
          ),
        ]),
      ]),
    );
  }

  Widget _controls() => Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          _Ctl(icon: Icons.speed, label: '${Store.i.speed.toStringAsFixed(1)}×', onTap: _speedSheet),
          _Ctl(icon: _paused ? Icons.play_arrow : Icons.pause, label: _paused ? L('Weiter', 'Resume') : 'Pause', onTap: _ended ? null : _togglePause, active: _paused),
          _Ctl(icon: Icons.subtitles_outlined, label: L('Englisch', 'English'), active: _showEn, onTap: () => setState(() => _showEn = !_showEn)),
          _Ctl(icon: Icons.edit_note, label: L('Notiz', 'Note'), onTap: _ended ? null : () => _addNote()),
          _RoundButton(color: C.red, icon: Icons.call_end, label: L('Auflegen', 'Hang up'), size: 54, onTap: _ended ? null : _hangUp),
        ]),
      );
}

class _Ctl extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool active;
  const _Ctl({required this.icon, required this.label, this.onTap, this.active = false});
  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        Material(
          color: active ? C.amber.withValues(alpha: 0.25) : C.surface2,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(width: 54, height: 54, child: Icon(icon, color: active ? C.amber : C.text)),
          ),
        ),
        const SizedBox(height: 8),
        Text(label, style: const TextStyle(color: C.muted, fontSize: 12)),
      ]);
}

class _Summary extends StatelessWidget {
  final CallRecord rec;
  final int newWords;
  final bool usedBrain;
  const _Summary({required this.rec, required this.newWords, required this.usedBrain});
  @override
  Widget build(BuildContext context) {
    final p = Curriculum.progress(Store.i.level);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(rec.completed ? L('Toll gemacht! 🎉', 'Well done! 🎉') : L('Anruf beendet', 'Call ended'), style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 4),
        Text(rec.scenarioTitle, style: const TextStyle(color: C.muted)),
        const SizedBox(height: 18),
        Row(children: [
          _kv(L('Dauer', 'Duration'), fmtDuration(rec.seconds)),
          _kv(L('Antworten', 'Answers'), '${rec.turnsDone}/${rec.turnsTotal}'),
          _kv(L('Aussprache', 'Pronunciation'), '${(rec.accuracy * 100).round()} %'),
          _kv(L('Neue Wörter', 'New words'), '$newWords'),
        ]),
        const SizedBox(height: 18),
        Text(L('Niveau ${Store.i.level}: ${(p.mastery * 100).round()} %', 'Level ${Store.i.level}: ${(p.mastery * 100).round()} %'), style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Bar(p.mastery, color: C.levelColors[Store.i.level]!),
        if (usedBrain) ...[
          const SizedBox(height: 10),
          Text(L('Lena hat mit dem Offline-KI-Modell auf deine Antworten reagiert.', 'Lena answered you with the offline AI model.'), style: TextStyle(color: C.muted, fontSize: 12)),
        ],
        if (Store.i.notes.isEmpty) ...[
          const SizedBox(height: 12),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.lightbulb_outline, color: C.amber, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                  L('Tipp: Drück im nächsten Anruf lange auf eine Sprechblase, um den Satz in deinen Notizen zu speichern.',
                      'Tip: in your next call, long-press a speech bubble to save that sentence to your notes.'),
                  style: const TextStyle(color: C.muted, fontSize: 13)),
            ),
          ]),
        ],
        const SizedBox(height: 20),
        SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
                icon: const Icon(Icons.insights),
                onPressed: () => Navigator.pop(context),
                label: Text(L('Fortschritt ansehen', 'See my progress')))),
      ]),
    );
  }

  Widget _kv(String k, String v) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(v, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
          Text(k, style: const TextStyle(color: C.muted, fontSize: 11.5)),
        ]),
      );
}

/// Rebuilds its child once a second (call timer) without touching the parent.
class _EverySecond extends StatefulWidget {
  final WidgetBuilder builder;
  const _EverySecond(this.builder);
  @override
  State<_EverySecond> createState() => _EverySecondState();
}

class _EverySecondState extends State<_EverySecond> {
  late final Timer _t = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  @override
  void initState() {
    super.initState();
    _t;
  }

  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}
