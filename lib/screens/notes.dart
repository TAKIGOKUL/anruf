import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../models.dart';
import '../services.dart';
import '../ui.dart';
import '../i18n.dart';

class NotesScreen extends StatelessWidget {
  const NotesScreen({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Store.i,
        builder: (context, _) {
          final notes = Store.i.notes;
          return Scaffold(
            backgroundColor: Colors.transparent,
            floatingActionButton: FloatingActionButton(
              backgroundColor: C.amber,
              foregroundColor: C.bg,
              onPressed: () => _edit(context),
              child: const Icon(Icons.add),
            ),
            body: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 96), children: [
              Text(L('Notizen', 'Notes'), style: Theme.of(context).textTheme.headlineLarge),
              const SizedBox(height: 4),
              const SizedBox(height: 12),
              if (!Store.i.notesTipSeen || notes.isEmpty) const _NotesHowTo(),
              const SizedBox(height: 16),
              if (notes.isEmpty)
                Padding(
                  padding: EdgeInsets.only(top: 60),
                  child: Center(child: Text(L('Noch keine Notizen.', 'No notes yet.'), style: TextStyle(color: C.muted))),
                ),
              for (final n in notes)
                Dismissible(
                  key: ValueKey(n.id),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 20),
                    child: const Icon(Icons.delete_outline, color: C.red),
                  ),
                  onDismissed: (_) => Store.i.deleteNote(n.id),
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: CardBox(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Expanded(child: Text(n.source, style: const TextStyle(color: C.amber, fontSize: 12, fontWeight: FontWeight.w600))),
                          Text('${n.created.day}.${n.created.month}.  ${n.created.hour.toString().padLeft(2, '0')}:${n.created.minute.toString().padLeft(2, '0')}',
                              style: const TextStyle(color: C.muted, fontSize: 12)),
                        ]),
                        if (n.quoteDe != null) ...[
                          const SizedBox(height: 8),
                          InkWell(
                            onTap: () => Voice.i.say(n.quoteDe!),
                            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text('„${n.quoteDe}“', style: const TextStyle(fontStyle: FontStyle.italic, fontSize: 15)),
                                  if (n.quoteEn != null) Text(n.quoteEn!, style: const TextStyle(color: C.muted, fontSize: 13)),
                                ]),
                              ),
                              const Icon(Icons.volume_up, size: 18, color: C.muted),
                            ]),
                          ),
                        ],
                        if (n.text.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(n.text, style: const TextStyle(fontSize: 15, height: 1.4)),
                        ],
                      ]),
                    ),
                  ),
                ),
            ]),
          );
        },
      );

  static Future<void> _edit(BuildContext context) async {
    final ctl = TextEditingController();
    final text = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: C.surface,
      builder: (c) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(c).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: ctl, autofocus: true, minLines: 3, maxLines: 8, decoration: InputDecoration(hintText: L('Neue Notiz…', 'New note…'))),
          const SizedBox(height: 12),
          SizedBox(width: double.infinity, child: FilledButton(onPressed: () => Navigator.pop(c, ctl.text), child: Text(L('Speichern', 'Save')))),
        ]),
      ),
    );
    if (text == null || text.trim().isEmpty) return;
    Store.i.addNote(Note(id: DateTime.now().microsecondsSinceEpoch.toString(), created: DateTime.now(), text: text.trim(), source: L('Eigene Notiz', 'My note')));
  }
}

/// Three ways to use notes, shown until the learner closes it.
class _NotesHowTo extends StatelessWidget {
  const _NotesHowTo();

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(color: C.amber.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(18), border: Border.all(color: C.amber.withValues(alpha: 0.35))),
        padding: const EdgeInsets.fromLTRB(16, 10, 6, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.lightbulb_outline, color: C.amber, size: 20),
            const SizedBox(width: 8),
            Expanded(child: Text(L('So nutzt du Notizen', 'How to use notes'), style: const TextStyle(fontWeight: FontWeight.w600))),
            if (Store.i.notes.isNotEmpty)
              IconButton(
                tooltip: L('Schließen', 'Close'),
                icon: const Icon(Icons.close, size: 18, color: C.muted),
                onPressed: () => Store.i.update(() => Store.i.notesTipSeen = true),
              ),
          ]),
          const SizedBox(height: 4),
          _step('1', L('Im Anruf eine Sprechblase lange drücken: der Satz landet hier, mit Übersetzung.',
              'During a call, long-press a speech bubble: the sentence lands here with its translation.')),
          _step('2', L('Oder im Anruf auf „Notiz“ tippen: der Anruf pausiert, und du schreibst in Ruhe.',
              'Or tap "Note" during a call: the call pauses while you write.')),
          _step('3', L('Hier mit + eigene Notizen anlegen. Auf einen Satz tippen, um ihn zu hören; nach links wischen zum Löschen.',
              'Add your own with +. Tap a sentence to hear it; swipe left to delete.')),
        ]),
      );

  Widget _step(String n, String text) => Padding(
        padding: const EdgeInsets.only(top: 6, right: 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$n.  ', style: const TextStyle(color: C.amber, fontWeight: FontWeight.w600)),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13, height: 1.35))),
        ]),
      );
}
