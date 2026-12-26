import 'dart:math';

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../models.dart';
import '../ui.dart';
import '../i18n.dart';

class ProgressScreen extends StatelessWidget {
  const ProgressScreen({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Store.i,
        builder: (context, _) {
          final s = Store.i;
          final p = Curriculum.progress(s.level);
          final calls = s.calls;
          final minutes = calls.fold<int>(0, (a, c) => a + c.seconds) ~/ 60;
          final next = Curriculum.nextLevel(s.level);
          return ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 32), children: [
            Text(L('Fortschritt', 'Progress'), style: Theme.of(context).textTheme.headlineLarge),
            const SizedBox(height: 16),
            // ── Level mastery
            CardBox(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  LevelChip(s.level),
                  const SizedBox(width: 10),
                  Expanded(child: Text(L('Niveau-Beherrschung', 'Level mastery'), style: Theme.of(context).textTheme.titleMedium)),
                  Text('${(p.mastery * 100).round()} %',
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: C.levelColors[s.level])),
                ]),
                const SizedBox(height: 12),
                Bar(p.mastery, color: C.levelColors[s.level]!, height: 10),
                const SizedBox(height: 18),
                _sub(L('Anrufe', 'Calls'), '${p.callsDone} / ${p.callsTarget}', p.calls, '30 %'),
                _sub(L('Aussprache (letzte 10)', 'Pronunciation (last 10)'), '${(p.avgAccuracy * 100).round()} % / ${(Curriculum.accuracyTarget * 100).round()} %', p.accuracy, '30 %'),
                _sub(L('Wörter gelernt', 'Words learned'), '${p.wordsLearned} / ${p.wordsTarget}', p.words, '40 %'),
                if (next != null) ...[
                  const SizedBox(height: 10),
                  if (p.ready)
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        icon: const Icon(Icons.trending_up),
                        label: Text(L('Aufsteigen zu $next', 'Move up to $next')),
                        onPressed: () => _promote(context, next),
                      ),
                    )
                  else
                    Text(_advice(p), style: const TextStyle(color: C.muted, fontSize: 13)),
                ] else if (p.ready)
                  Padding(
                    padding: EdgeInsets.only(top: 10),
                    child: Text(L('C1 gemeistert. Herzlichen Glückwunsch! 🎓', 'C1 mastered. Congratulations! 🎓'), style: TextStyle(color: C.green, fontWeight: FontWeight.w600)),
                  ),
              ]),
            ),
            const SizedBox(height: 12),
            // ── Headline stats
            Row(children: [
              _stat('🔥', '${s.streak}', L('Tage in Folge', 'Day streak')),
              const SizedBox(width: 10),
              _stat('📞', '${calls.length}', L('Anrufe', 'Calls')),
              const SizedBox(width: 10),
              _stat('⏱', '$minutes', L('Minuten', 'Minutes')),
            ]),
            const SizedBox(height: 12),
            // ── Accuracy trend
            CardBox(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Label(L('Aussprache-Genauigkeit', 'Pronunciation accuracy')),
                const SizedBox(height: 4),
                Text(L('Letzte 30 Anrufe · Ziel 85 %', 'Last 30 calls · goal 85 %'), style: TextStyle(color: C.muted, fontSize: 12.5)),
                const SizedBox(height: 16),
                SizedBox(height: 170, child: calls.length < 2 ? _empty(L('Nach zwei Anrufen erscheint hier dein Verlauf.', 'Your history appears here after two calls.')) : _AccuracyChart(calls)),
              ]),
            ),
            const SizedBox(height: 12),
            // ── Activity heatmap
            CardBox(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Label(L('Aktivität · 4 Wochen', 'Activity · 4 weeks')),
                const SizedBox(height: 14),
                _Activity(calls),
              ]),
            ),
            const SizedBox(height: 12),
            // ── Words per level
            CardBox(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Label(L('Wortschatz nach Niveau', 'Vocabulary by level')),
                const SizedBox(height: 12),
                for (final l in ['A1', 'A2', ...levels]) _wordRow(l),
              ]),
            ),
            const SizedBox(height: 12),
            // ── Categories
            CardBox(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Label(L('Geübte Situationen', 'Situations practised')),
                const SizedBox(height: 12),
                ..._categories(calls),
              ]),
            ),
            const SizedBox(height: 12),
            // ── Journey
            CardBox(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Label(L('Meilensteine', 'Milestones')),
                const SizedBox(height: 8),
                for (final l in levels)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: LevelChip(l, small: true),
                    title: Text(s.levelReachedAt[l] == null
                        ? (levels.indexOf(l) <= levels.indexOf(s.level) ? L('Startniveau', 'Starting level') : L('noch nicht erreicht', 'not reached yet'))
                        : L('erreicht am ${_date(DateTime.parse(s.levelReachedAt[l]!))}', 'reached on ${_date(DateTime.parse(s.levelReachedAt[l]!))}')),
                    trailing: levels.indexOf(l) < levels.indexOf(s.level)
                        ? const Icon(Icons.check_circle, color: C.green)
                        : l == s.level
                            ? const Icon(Icons.radio_button_checked, color: C.amber)
                            : const Icon(Icons.lock_outline, color: C.muted),
                  ),
              ]),
            ),
          ]);
        },
      );

  static String _date(DateTime d) => '${d.day}.${d.month}.${d.year}';

  static String _advice(LevelProgress p) {
    final gaps = <String>[];
    if (p.calls < 1) gaps.add(L('${p.callsTarget - p.callsDone} weitere Anrufe', '${p.callsTarget - p.callsDone} more calls'));
    if (p.accuracy < 1) gaps.add(L('Aussprache auf ${(Curriculum.accuracyTarget * 100).round()} %', 'pronunciation at ${(Curriculum.accuracyTarget * 100).round()} %'));
    if (p.words < 1) gaps.add(L('${p.wordsTarget - p.wordsLearned} weitere Wörter', '${p.wordsTarget - p.wordsLearned} more words'));
    return L('Bis zum Aufstieg: ', 'To move up: ') + gaps.join(' · ');
  }

  static void _promote(BuildContext context, String next) => showDialog(
        context: context,
        builder: (c) => AlertDialog(
          backgroundColor: C.surface,
          title: Text(L('Weiter zu $next?', 'Move on to $next?')),
          content: Text(L('Lena spricht dann schneller, idiomatischer und mit anspruchsvolleren Themen. Wiederholungen der alten Stufe bleiben dabei.', 'Lena will then speak faster and more idiomatically, about harder topics. Reviews from the old level stay in.')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: Text(L('Noch nicht', 'Not yet'))),
            FilledButton(
                onPressed: () {
                  Curriculum.promote();
                  Navigator.pop(c);
                },
                child: Text(L('Aufsteigen', 'Move up'))),
          ],
        ),
      );

  static Widget _sub(String label, String value, double v, String weight) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(label, style: const TextStyle(fontSize: 13.5)),
            Text('  · $weight', style: const TextStyle(color: C.muted, fontSize: 11)),
            const Spacer(),
            Text(value, style: const TextStyle(color: C.muted, fontSize: 13)),
          ]),
          const SizedBox(height: 6),
          Bar(v, color: v >= 1 ? C.green : C.blue, height: 6),
        ]),
      );

  static Widget _stat(String icon, String value, String label) => Expanded(
        child: CardBox(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(icon, style: const TextStyle(fontSize: 18)),
            const SizedBox(height: 6),
            Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
            Text(label, style: const TextStyle(color: C.muted, fontSize: 12)),
          ]),
        ),
      );

  static Widget _empty(String t) => Center(child: Text(t, style: const TextStyle(color: C.muted), textAlign: TextAlign.center));

  static Widget _wordRow(String l) {
    final total = Content.i.vocab.where((v) => v.level == l).length;
    if (total == 0) return const SizedBox.shrink();
    final learned = Store.i.learnedCount(l);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(children: [
        SizedBox(width: 34, child: Text(l, style: TextStyle(fontWeight: FontWeight.w700, color: C.levelColors[l] ?? C.muted))),
        Expanded(child: Bar(learned / total, color: C.levelColors[l] ?? C.muted, height: 6)),
        SizedBox(width: 74, child: Text('$learned/$total', textAlign: TextAlign.right, style: const TextStyle(color: C.muted, fontSize: 12.5))),
      ]),
    );
  }

  static List<Widget> _categories(List<CallRecord> calls) {
    if (calls.isEmpty) return [Text(L('Noch keine Anrufe.', 'No calls yet.'), style: TextStyle(color: C.muted))];
    final counts = <String, int>{};
    for (final c in calls) {
      counts[c.category] = (counts[c.category] ?? 0) + 1;
    }
    final sorted = counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final top = sorted.first.value;
    return [
      for (final e in sorted.take(8))
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(children: [
            SizedBox(width: 120, child: Text(categoryLabelOf(categoryLabels, e.key) ?? (e.key == 'smalltalk' ? 'Smalltalk' : e.key), style: const TextStyle(fontSize: 13))),
            Expanded(child: Bar(e.value / top, color: C.amber, height: 6)),
            SizedBox(width: 30, child: Text('${e.value}', textAlign: TextAlign.right, style: const TextStyle(color: C.muted, fontSize: 12.5))),
          ]),
        ),
    ];
  }
}

class _AccuracyChart extends StatelessWidget {
  final List<CallRecord> calls;
  const _AccuracyChart(this.calls);

  @override
  Widget build(BuildContext context) {
    final recent = calls.length > 30 ? calls.sublist(calls.length - 30) : calls;
    final spots = [for (var i = 0; i < recent.length; i++) FlSpot(i.toDouble(), (recent[i].accuracy * 100).clamp(0, 100))];
    // rolling mean of 5 to show the trend through the daily noise
    final trend = [
      for (var i = 0; i < recent.length; i++)
        FlSpot(i.toDouble(), () {
          final w = recent.sublist(max(0, i - 4), i + 1);
          return w.fold<double>(0, (a, c) => a + c.accuracy) / w.length * 100;
        }()),
    ];
    return LineChart(LineChartData(
      minY: 0,
      maxY: 100,
      minX: 0,
      maxX: max(1, recent.length - 1).toDouble(),
      gridData: FlGridData(
        drawVerticalLine: false,
        horizontalInterval: 25,
        getDrawingHorizontalLine: (_) => const FlLine(color: C.line, strokeWidth: 1),
      ),
      borderData: FlBorderData(show: false),
      titlesData: FlTitlesData(
        topTitles: const AxisTitles(),
        rightTitles: const AxisTitles(),
        bottomTitles: const AxisTitles(),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 34,
            interval: 25,
            getTitlesWidget: (v, _) => Text('${v.round()}', style: const TextStyle(color: C.muted, fontSize: 11)),
          ),
        ),
      ),
      extraLinesData: ExtraLinesData(horizontalLines: [
        HorizontalLine(y: Curriculum.accuracyTarget * 100, color: C.green.withValues(alpha: 0.6), strokeWidth: 1, dashArray: [4, 4]),
      ]),
      lineTouchData: const LineTouchData(enabled: false),
      lineBarsData: [
        LineChartBarData(
          spots: spots,
          color: C.blue.withValues(alpha: 0.35),
          barWidth: 1.5,
          dotData: FlDotData(
            getDotPainter: (_, _, _, _) => FlDotCirclePainter(radius: 2.5, color: C.blue, strokeWidth: 0),
          ),
        ),
        LineChartBarData(
          spots: trend,
          isCurved: true,
          color: C.amber,
          barWidth: 3,
          dotData: const FlDotData(show: false),
          belowBarData: BarAreaData(show: true, color: C.amber.withValues(alpha: 0.08)),
        ),
      ],
    ));
  }
}

class _Activity extends StatelessWidget {
  final List<CallRecord> calls;
  const _Activity(this.calls);

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final start = DateTime(today.year, today.month, today.day).subtract(const Duration(days: 27));
    final perDay = <int, int>{};
    for (final c in calls) {
      final d = DateTime(c.start.year, c.start.month, c.start.day).difference(start).inDays;
      if (d >= 0 && d < 28) perDay[d] = (perDay[d] ?? 0) + c.seconds;
    }
    const wd = ['M', 'D', 'M', 'D', 'F', 'S', 'S'];
    return Column(children: [
      Row(children: [
        for (var i = 0; i < 7; i++)
          Expanded(child: Center(child: Text(wd[(start.weekday - 1 + i) % 7], style: const TextStyle(color: C.muted, fontSize: 11)))),
      ]),
      const SizedBox(height: 6),
      for (var w = 0; w < 4; w++)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(children: [
            for (var d = 0; d < 7; d++)
              Expanded(
                child: Center(
                  child: Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(7),
                      color: perDay[w * 7 + d] == null
                          ? C.surface2
                          : C.amber.withValues(alpha: (0.3 + (perDay[w * 7 + d]! / 900)).clamp(0.3, 1.0)),
                      border: w * 7 + d == 27 ? Border.all(color: C.text, width: 1.2) : null,
                    ),
                  ),
                ),
              ),
          ]),
        ),
    ]);
  }
}
