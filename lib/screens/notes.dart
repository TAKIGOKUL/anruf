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
              Text(L('Tipp: Im Anruf eine Sprechblase lange drücken, um sie hier zu speichern.', 'Tip: during a call, long-press a speech bubble to save it here.'), style: TextStyle(color: C.muted, fontSize: 13)),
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
