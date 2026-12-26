import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../ui.dart';
import '../i18n.dart';

/// "So funktioniert's": a plain-language cheat sheet for every control.
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(L('So funktioniert\'s', 'How it works'))),
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
          _Section(L('Die Anrufe', 'The calls'), [
            _Item(Icons.nights_stay_outlined, 'Lena ruft dich abends an (jetzt: ${Store.i.callTimes.map(fmtTime).join(', ')} Uhr).',
                'Lena calls you in the evening (now: ${Store.i.callTimes.map(fmtTime).join(', ')}). Change the times in Settings.'),
            _Item(Icons.call, 'Du kannst auch jederzeit selbst anrufen: „Jetzt anrufen“ auf dem Heute-Tab.',
                'You can also call her yourself any time: “Call now” on the Today tab.'),
          ]),
          _Section(L('Während des Anrufs', 'During a call'), [
            _Item(Icons.mic, '„Frei sprechen“: Antworte einfach laut. Tippe auf „Fertig“, wenn du fertig bist.',
                '“Speak freely”: just answer out loud. Tap “Done” when you have finished.'),
            _Item(Icons.send, 'Nicht sprechen können? Antwort tippen und auf den Pfeil tippen. Lena reagiert genauso.',
                'Can\'t talk right now? Type your answer and tap the arrow. Lena reacts the same way.'),
            _Item(Icons.replay, '„Langsam“: Lena wiederholt ihren letzten Satz langsamer.', '“Slower”: Lena repeats her last line more slowly.'),
            _Item(Icons.lightbulb_outline, 'Glühbirne: zeigt einen Hinweis und eine Beispielantwort, die du vorlesen kannst.',
                'Light bulb: shows a hint and a sample answer you can read out.'),
            _Item(Icons.translate, 'Auf Englisch tippen → übersetzen → den deutschen Satz laut sagen.',
                'Type in English, translate it, then say the German sentence out loud.'),
            _Item(Icons.subtitles_outlined, '„Englisch“ blendet Untertitel ein oder aus.', '“English” shows or hides subtitles.'),
            _Item(Icons.speed, 'Tempo: Lena spricht langsamer oder schneller.', 'Speed: Lena speaks slower or faster.'),
            _Item(Icons.pause, 'Pause: Zeit zum Nachdenken oder für eine Notiz.', 'Pause: time to think or to take a note.'),
            _Item(Icons.skip_next, 'Nach zwei Versuchen erscheint „Weiter“ – kein Stress.', 'After two tries “Next” appears, so no stress.'),
          ]),
          _Section(L('Lernen', 'Learning'), [
            _Item(Icons.menu_book_outlined, 'Wörter-Tab: nach Themen sortiert. Karteikarten üben die Wörter, die du noch nicht kannst.',
                'Words tab: sorted by topic. Flashcards practise the words you don’t know yet.'),
            _Item(Icons.insights_outlined, 'Fortschritt-Tab: Wenn du bereit bist, steigst du ins nächste Niveau auf.',
                'Progress tab: move up to the next level when you are ready.'),
            _Item(Icons.edit_note_outlined, 'Notizen: alles, was du während eines Anrufs notierst.', 'Notes: everything you write down during a call.'),
          ]),
          _Section(L('Klingelt nicht?', 'Not ringing?'), [
            _Item(Icons.verified_user_outlined,
                'Einstellungen → „Berechtigungen prüfen“. Akku-Optimierung für Anruf ausschalten hilft auf manchen Handys.',
                'Settings → “Check permissions”. Turning off battery optimisation for Anruf helps on some phones.'),
            _Item(Icons.ring_volume, 'Einstellungen → „Test-Anruf in 10 Sekunden“ zeigt, ob alles klappt.',
                'Settings → “Test call in 10 seconds” shows whether everything works.'),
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
        title: Text(Lang.i.en ? en : de, style: const TextStyle(fontSize: 14.5, height: 1.35)),
        subtitle: Lang.i.en ? null : Text(en, style: const TextStyle(color: C.muted, fontSize: 12, fontStyle: FontStyle.italic)),
      );
}
