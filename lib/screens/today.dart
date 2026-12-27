import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../models.dart';
import '../ui.dart';
import '../services.dart';
import '../updater.dart';
import 'call.dart';
import 'help.dart';
import 'settings.dart';
import 'vocab.dart';
import '../i18n.dart';

class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key});
  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  late final Timer _tick;
  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) => setState(() {}));
    WidgetsBinding.instance.addPostFrameCallback((_) => Future.delayed(const Duration(milliseconds: 900), _vocabPopup));
  }

  /// Once a day, a small pop-up with three words to practise.
  Future<void> _vocabPopup() async {
    final s = Store.i;
    final today = DateTime.now().toIso8601String().substring(0, 10);
    if (!mounted || !s.onboarded || s.vocabPopupDay == today || ModalRoute.of(context)?.isCurrent != true) return;
    final set = dailyPracticeSet();
    if (set.isEmpty) return;
    s.update(() => s.vocabPopupDay = today);
    final review = wordsToReview().length;
    await showModalBottomSheet(
      context: context,
      backgroundColor: C.surface,
      showDragHandle: true,
      builder: (c) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(L('Wörter des Tages', 'Words of the day'), style: Theme.of(c).textTheme.headlineMedium),
          const SizedBox(height: 4),
          Text(
              review > 0
                  ? L('$review Wörter aus deinen Anrufen warten aufs Wiederholen.', '$review words from your calls are waiting for review.')
                  : L('Drei neue Wörter auf deinem Niveau.', 'Three new words at your level.'),
              style: const TextStyle(color: C.muted)),
          const SizedBox(height: 14),
          for (final v in set.take(3))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: InkWell(
                onTap: () => Voice.i.say(v.de),
                borderRadius: BorderRadius.circular(12),
                child: Row(children: [
                  const Icon(Icons.volume_up, size: 18, color: C.muted),
                  const SizedBox(width: 10),
                  Expanded(child: Text(v.de, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600))),
                  Flexible(child: Text(v.en, textAlign: TextAlign.right, style: const TextStyle(color: C.muted))),
                ]),
              ),
            ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: TextButton(onPressed: () => Navigator.pop(c), child: Text(L('Später', 'Later')))),
            const SizedBox(width: 10),
            Expanded(
              child: Shimmer(
                child: FilledButton(
                  onPressed: () {
                    Navigator.pop(c);
                    openFlashcards(context, set, L('Üben', 'Practise'));
                  },
                  child: Text(L('Jetzt üben', 'Practise now')),
                ),
              ),
            ),
          ]),
        ]),
      ),
    );
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 11) return L('Guten Morgen', 'Good morning');
    if (h < 17) return L('Guten Tag', 'Good afternoon');
    return L('Guten Abend', 'Good evening');
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Store.i,
        builder: (context, _) {
          final s = Store.i;
          final p = Curriculum.progress(s.level);
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              Row(children: [
                Expanded(child: Text(_greeting(), style: Theme.of(context).textTheme.headlineLarge)),
                const LangSwitch(),
                IconButton(
                  tooltip: L('So funktioniert\'s', 'How it works'),
                  icon: const Icon(Icons.help_outline, color: C.muted),
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HelpScreen())),
                ),
                IconButton(
                  tooltip: L('Einstellungen', 'Settings'),
                  icon: const Icon(Icons.tune, color: C.muted),
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
                ),
              ]),
              const SizedBox(height: 4),
              Text(L('Lena ruft dich abends an – ${s.callTimes.length}× am Tag ein kurzes Gespräch auf Deutsch.', 'Lena calls you in the evening: ${s.callTimes.length} short German chats a day.'),
                  style: const TextStyle(color: C.muted)),
              const _UpdateBanner(),
              const SizedBox(height: 20),
              _NextCallCard(),
              if (s.calls.isEmpty) ...[
                const SizedBox(height: 14),
                const _FirstCallTip(),
              ],
              const SizedBox(height: 14),
              const _WordOfDay(),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(child: _Stat(icon: Icons.local_fire_department, color: C.amber, value: '${s.streak}', label: L('Tage in Folge', 'Day streak'))),
                const SizedBox(width: 10),
                Expanded(child: _Stat(icon: Icons.call, color: C.green, value: '${s.calls.where((c) => c.completed).length}', label: L('Anrufe', 'Calls'))),
                const SizedBox(width: 10),
                Expanded(child: _Stat(icon: Icons.translate, color: C.blue, value: '${s.learnedCount()}', label: L('Wörter gelernt', 'Words learned'))),
              ]),
              const SizedBox(height: 14),
              CardBox(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Label(L('Dein Weg', 'Your path')),
                    const Spacer(),
                    LevelChip(s.level),
                  ]),
                  const SizedBox(height: 14),
                  _Journey(),
                  const SizedBox(height: 16),
                  Text(L('Niveau ${s.level}: ${(p.mastery * 100).round()} % gemeistert', 'Level ${s.level}: ${(p.mastery * 100).round()} % mastered'),
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  Bar(p.mastery, color: C.levelColors[s.level]!),
                  const SizedBox(height: 8),
                  Text(
                    p.ready
                        ? L('Bereit für ${Curriculum.nextLevel(s.level) ?? 'mehr'}! Steig im Fortschritt-Tab auf.', 'Ready for ${Curriculum.nextLevel(s.level) ?? 'more'}! Move up in the Progress tab.')
                        : L('Noch ${(p.callsTarget - p.callsDone).clamp(0, 999)} Anrufe · ${(p.wordsTarget - p.wordsLearned).clamp(0, 9999)} Wörter bis zum nächsten Niveau', '${(p.callsTarget - p.callsDone).clamp(0, 999)} calls · ${(p.wordsTarget - p.wordsLearned).clamp(0, 9999)} words to the next level'),
                    style: const TextStyle(color: C.muted, fontSize: 13),
                  ),
                ]),
              ),
              if (s.calls.isNotEmpty) ...[
                const SizedBox(height: 22),
                Label(L('Letzte Anrufe', 'Recent calls')),
                const SizedBox(height: 10),
                for (final c in s.calls.reversed.take(4)) _CallRow(c),
              ],
            ],
          );
        },
      );
}

class _NextCallCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final s = Store.i;
    final now = DateTime.now();
    final next = s.nextCall(now);
    final done = s.callsToday;
    final total = s.callTimes.length;
    String line;
    if (!s.dailyCall || next == null) {
      line = L('Tägliche Anrufe sind ausgeschaltet', 'Daily calls are switched off');
    } else {
      final diff = next.difference(now);
      final hh = fmtTime(next.hour * 60 + next.minute);
      final when = next.day == now.day ? L('um $hh', 'at $hh') : L('morgen um $hh', 'tomorrow at $hh');
      line = diff.inMinutes < 60
          ? L('Lena ruft in ${diff.inMinutes} Min. an ($hh)', 'Lena calls in ${diff.inMinutes} min ($hh)')
          : L('Nächster Anruf $when · in ${diff.inHours} Std. ${diff.inMinutes % 60} Min.', 'Next call $when · in ${diff.inHours} h ${diff.inMinutes % 60} min');
    }
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: const LinearGradient(
          colors: [Color(0xFF3A2A1E), Color(0xFF1C1A24)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const CircleAvatar(radius: 24, backgroundColor: C.amber, child: Text('L', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: C.bg))),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(L('Lena aus Berlin', 'Lena from Berlin'), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(line, style: const TextStyle(color: C.muted, fontSize: 13)),
            ]),
          ),
        ]),
        if (s.dailyCall && total > 0) ...[
          const SizedBox(height: 14),
          Row(children: [
            for (var i = 0; i < total; i++) ...[
              Expanded(
                child: Container(
                  height: 6,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(3),
                    color: i < done ? C.green : C.surface2,
                  ),
                ),
              ),
              if (i < total - 1) const SizedBox(width: 6),
            ],
            const SizedBox(width: 10),
            Text(L('Heute ${done.clamp(0, 99)}/$total', 'Today ${done.clamp(0, 99)}/$total'), style: const TextStyle(color: C.muted, fontSize: 12, fontWeight: FontWeight.w600)),
          ]),
        ],
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: C.green,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
            icon: const Icon(Icons.call),
            label: Text(L('Jetzt anrufen', 'Call now'), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            onPressed: () => Navigator.push(context, MaterialPageRoute(fullscreenDialog: true, builder: (_) => const CallScreen())),
          ),
        ),
      ]),
    );
  }
}

class _Journey extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final cur = levels.indexOf(Store.i.level);
    return Row(children: [
      for (var i = 0; i < levels.length; i++) ...[
        Column(children: [
          Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i <= cur ? C.levelColors[levels[i]] : C.surface2,
            ),
            child: i < cur
                ? const Icon(Icons.check, size: 20, color: C.bg)
                : Text(levels[i], style: TextStyle(fontWeight: FontWeight.w700, color: i == cur ? C.bg : C.muted)),
          ),
        ]),
        if (i < levels.length - 1)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Bar(i < cur ? 1 : (i == cur ? Curriculum.progress(levels[i]).mastery : 0),
                  color: C.levelColors[levels[i]]!, height: 4),
            ),
          ),
      ],
    ]);
  }
}

class _Stat extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String value, label;
  const _Stat({required this.icon, required this.color, required this.value, required this.label});
  @override
  Widget build(BuildContext context) => CardBox(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 8),
          Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          Text(label, style: const TextStyle(color: C.muted, fontSize: 12)),
        ]),
      );
}

class _CallRow extends StatelessWidget {
  final CallRecord c;
  const _CallRow(this.c);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: CardBox(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(children: [
            Icon(c.completed ? Icons.call_received : Icons.call_missed, color: c.completed ? C.green : C.red, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c.scenarioTitle, style: const TextStyle(fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(L('${c.start.day}.${c.start.month}. · ${fmtDuration(c.seconds)} · ${c.turnsDone}/${c.turnsTotal} Antworten', '${c.start.day}.${c.start.month}. · ${fmtDuration(c.seconds)} · ${c.turnsDone}/${c.turnsTotal} answers'),
                    style: const TextStyle(color: C.muted, fontSize: 12)),
              ]),
            ),
            LevelChip(c.level, small: true),
            const SizedBox(width: 8),
            Text('${(c.accuracy * 100).round()} %', style: const TextStyle(fontWeight: FontWeight.w600)),
          ]),
        ),
      );
}

class _UpdateBanner extends StatelessWidget {
  const _UpdateBanner();
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Release?>(
        valueListenable: Updater.i.available,
        builder: (context, r, _) => r == null
            ? const SizedBox.shrink()
            : Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Material(
                  color: C.blue.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(16),
                  child: ListTile(
                    leading: const Icon(Icons.system_update, color: C.blue),
                    title: Text(L('Update ${r.tag} verfügbar', 'Update ${r.tag} available'), style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(L('Tippe zum Herunterladen und Installieren.', 'Tap to download and install.')),
                    onTap: () => showUpdateSheet(context, r),
                  ),
                ),
              ),
      );
}

class _FirstCallTip extends StatelessWidget {
  const _FirstCallTip();
  @override
  Widget build(BuildContext context) => CardBox(
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.lightbulb_outline, color: C.amber),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              Lang.i.en
                  ? 'First call? Tap “Call now”. Lena speaks slowly and you answer with the microphone. '
                      'If you get stuck, tap “Help” and she shows you a sample answer.'
                  : 'Erster Anruf? Tippe auf „Jetzt anrufen“. Lena spricht langsam, du antwortest mit dem Mikrofon. '
                      'Wenn du nicht weiterweißt, tippe auf „Hilfe“ – dann zeigt sie dir eine Beispielantwort.',
              style: const TextStyle(fontSize: 13, height: 1.4),
            ),
          ),
        ]),
      );
}

/// One word a day, picked deterministically from the learner's level.
class _WordOfDay extends StatelessWidget {
  const _WordOfDay();
  @override
  Widget build(BuildContext context) {
    final pool = Content.i.wordsAt(Store.i.level).where((w) => !Store.i.word(w.id).learned).toList();
    final all = pool.isEmpty ? Content.i.wordsAt(Store.i.level).toList() : pool;
    if (all.isEmpty) return const SizedBox.shrink();
    final now = DateTime.now();
    final w = all[(now.year * 400 + now.month * 32 + now.day) % all.length];
    final ex = w.examples.isEmpty ? null : w.examples.first;
    return CardBox(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Label(L('Wort des Tages', 'Word of the day')),
          const Spacer(),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.volume_up, color: C.amber),
            onPressed: () => Voice.i.say(w.spoken),
          ),
        ]),
        Text(w.de, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
        Text(w.en, style: const TextStyle(color: C.muted)),
        if (ex != null) ...[
          const SizedBox(height: 8),
          Text('„${ex.de}“', style: const TextStyle(fontStyle: FontStyle.italic, fontSize: 13)),
        ],
      ]),
    );
  }
}
