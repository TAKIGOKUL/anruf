import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../ui.dart';

/// "So funktioniert's": a plain-language cheat sheet for every control.
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('So funktioniert\'s')),
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
          _Section('Die Anrufe', [
            _Item(Icons.nights_stay_outlined, 'Lena ruft dich abends an (jetzt: ${Store.i.callTimes.map(fmtTime).join(', ')} Uhr).',
                'Lena calls you in the evening. Change the times in Settings.'),
            const _Item(Icons.call, 'Du kannst auch jederzeit selbst anrufen: „Jetzt anrufen“ auf dem Heute-Tab.',
                'You can also start a call yourself any time.'),
          ]),
          const _Section('Während des Anrufs', [
            _Item(Icons.mic, '„Frei sprechen“: Antworte einfach laut. Tippe auf „Fertig“, wenn du fertig bist.',
                'Tap the mic and answer out loud.'),
            _Item(Icons.send, 'Nicht sprechen können? Antwort tippen und auf den Pfeil tippen. Lena reagiert genauso.',
                'Can\'t talk right now? Type your answer and tap send.'),
            _Item(Icons.replay, '„Langsam“: Lena wiederholt ihren letzten Satz langsamer.', 'Lena repeats her last line more slowly.'),
            _Item(Icons.lightbulb_outline, 'Glühbirne: zeigt einen Hinweis und eine Beispielantwort, die du vorlesen kannst.',
                'The bulb shows a hint and a sample answer.'),
            _Item(Icons.translate, 'Auf Englisch tippen → übersetzen → den deutschen Satz laut sagen.',
                'Type in English, translate, then say it out loud.'),
            _Item(Icons.subtitles_outlined, '„Englisch“ blendet Untertitel ein oder aus.', 'Toggle English subtitles.'),
            _Item(Icons.speed, 'Tempo: Lena spricht langsamer oder schneller.', 'Change how fast Lena speaks.'),
            _Item(Icons.pause, 'Pause: Zeit zum Nachdenken oder für eine Notiz.', 'Pause to think or take a note.'),
            _Item(Icons.skip_next, 'Nach zwei Versuchen erscheint „Weiter“ – kein Stress.', 'After two tries you can skip.'),
          ]),
          const _Section('Lernen', [
            _Item(Icons.menu_book_outlined, 'Wörter-Tab: nach Themen sortiert. Karteikarten üben die Wörter, die du noch nicht kannst.',
                'Words are grouped by topic. Flashcards drill what you don’t know yet.'),
            _Item(Icons.insights_outlined, 'Fortschritt-Tab: Wenn du bereit bist, steigst du ins nächste Niveau auf.',
                'Level up from the Progress tab when you are ready.'),
            _Item(Icons.edit_note_outlined, 'Notizen: alles, was du während eines Anrufs notierst.', 'Notes you take during calls.'),
          ]),
          const _Section('Klingelt nicht?', [
            _Item(Icons.verified_user_outlined,
                'Einstellungen → „Berechtigungen prüfen“. Akku-Optimierung für Anruf ausschalten hilft auf manchen Handys.',
                'Check permissions in Settings; turning off battery optimisation helps on some phones.'),
            _Item(Icons.ring_volume, 'Einstellungen → „Test-Anruf in 10 Sekunden“ zeigt, ob alles klappt.',
                'Use the 10-second test call to check.'),
          ]),
        ]),
      );
}

class _Section extends StatelessWidget {
  final String title;
  final List<Widget> items;
  const _Section(this.title, this.items);
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.fromLTRB(4, 18, 4, 8), child: Label(title)),
        CardBox(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: items)),
      ]);
}

class _Item extends StatelessWidget {
  final IconData icon;
  final String de, en;
  const _Item(this.icon, this.de, this.en);
  @override
  Widget build(BuildContext context) => ListTile(
        leading: Icon(icon, color: C.amber),
        title: Text(de, style: const TextStyle(fontSize: 14.5, height: 1.35)),
        subtitle: Text(en, style: const TextStyle(color: C.muted, fontSize: 12, fontStyle: FontStyle.italic)),
      );
}
