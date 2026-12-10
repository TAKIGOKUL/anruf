import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../models.dart';
import '../ui.dart';
import 'call.dart';
import 'settings.dart';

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
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 11) return 'Guten Morgen';
    if (h < 17) return 'Guten Tag';
    return 'Guten Abend';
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
                IconButton(
                  icon: const Icon(Icons.tune, color: C.muted),
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
                ),
              ]),
              const SizedBox(height: 4),
              Text('Dein Abendanruf auf Deutsch – jeden Tag ein Stück näher an C1.',
                  style: const TextStyle(color: C.muted)),
              const SizedBox(height: 20),
              _NextCallCard(),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(child: _Stat(icon: Icons.local_fire_department, color: C.amber, value: '${s.streak}', label: 'Tage in Folge')),
                const SizedBox(width: 10),
                Expanded(child: _Stat(icon: Icons.call, color: C.green, value: '${s.calls.where((c) => c.completed).length}', label: 'Anrufe')),
                const SizedBox(width: 10),
                Expanded(child: _Stat(icon: Icons.translate, color: C.blue, value: '${s.learnedCount()}', label: 'Wörter gelernt')),
              ]),
              const SizedBox(height: 14),
              CardBox(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const Label('Dein Weg'),
                    const Spacer(),
                    LevelChip(s.level),
                  ]),
                  const SizedBox(height: 14),
                  _Journey(),
                  const SizedBox(height: 16),
                  Text('Niveau ${s.level}: ${(p.mastery * 100).round()} % gemeistert',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  Bar(p.mastery, color: C.levelColors[s.level]!),
                  const SizedBox(height: 8),
                  Text(
                    p.ready
                        ? 'Bereit für ${Curriculum.nextLevel(s.level) ?? 'mehr'}! Steig im Fortschritt-Tab auf.'
                        : 'Noch ${(p.callsTarget - p.callsDone).clamp(0, 999)} Anrufe · ${(p.wordsTarget - p.wordsLearned).clamp(0, 9999)} Wörter bis zum nächsten Niveau',
                    style: const TextStyle(color: C.muted, fontSize: 13),
                  ),
                ]),
              ),
              if (s.calls.isNotEmpty) ...[
                const SizedBox(height: 22),
                const Label('Letzte Anrufe'),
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
    var next = DateTime(now.year, now.month, now.day, s.callHour, s.callMinute);
    if (!next.isAfter(now)) next = next.add(const Duration(days: 1));
    final diff = next.difference(now);
    final hh = '${s.callHour.toString().padLeft(2, '0')}:${s.callMinute.toString().padLeft(2, '0')}';
    final line = !s.dailyCall
        ? 'Täglicher Anruf ist ausgeschaltet'
        : s.calledToday
            ? 'Heute schon telefoniert ✓  Nächster Anruf morgen um $hh'
            : 'Lena ruft in ${diff.inHours} Std. ${diff.inMinutes % 60} Min. an ($hh)';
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
              const Text('Lena aus Berlin', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(line, style: const TextStyle(color: C.muted, fontSize: 13)),
            ]),
          ),
        ]),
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
            label: const Text('Jetzt anrufen', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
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
                Text('${c.start.day}.${c.start.month}. · ${fmtDuration(c.seconds)} · ${c.turnsDone}/${c.turnsTotal} Antworten',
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
