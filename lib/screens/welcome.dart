import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../services.dart';
import '../ui.dart';

/// First-run tour: what the app does, how a call works, pick a level and the
/// evening call times, then grant permissions. Every page has a short English
/// line so a B1 learner is never lost.
class WelcomeScreen extends StatefulWidget {
  final bool replay;
  final VoidCallback? onDone;
  const WelcomeScreen({super.key, this.replay = false, this.onDone});
  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final _pc = PageController();
  int _page = 0;
  static const _count = 4;

  void _next() => _page < _count - 1
      ? _pc.nextPage(duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic)
      : _finish();

  Future<void> _finish() async {
    final s = Store.i;
    if (!widget.replay) {
      await CallAlarm.i.requestPermissions();
      await Voice.i.ensureMic();
    }
    s.update(() => s.onboarded = true);
    await CallAlarm.i.schedule();
    if (!mounted) return;
    if (widget.replay) {
      Navigator.pop(context);
    } else {
      widget.onDone?.call();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Column(children: [
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: _finish, child: Text(_page == _count - 1 ? ' ' : 'Überspringen')),
            ),
            Expanded(
              child: PageView(
                controller: _pc,
                onPageChanged: (i) => setState(() => _page = i),
                children: [
                  _Page(
                    top: Image.asset('assets/images/logo.png', width: 132, height: 132),
                    title: 'Willkommen bei Anruf',
                    body: 'Jeden Abend ruft dich Lena aus Berlin an. Ihr sprecht ein paar Minuten über echte Alltagsthemen – '
                        'so wird Deutschsprechen zur Gewohnheit.',
                    en: 'Every evening Lena from Berlin calls you for a short German conversation.',
                  ),
                  const _Page(
                    top: _Steps(),
                    title: 'So läuft ein Anruf',
                    body: 'Lena fragt etwas. Du antwortest einfach laut. Hängst du fest, tippe auf „Hilfe“ und lies die Beispielantwort vor. '
                        'Neue Wörter landen automatisch in deinem Wortschatz.',
                    en: 'Lena asks, you answer out loud. Stuck? Tap “Hilfe” for a sample answer.',
                  ),
                  _Page(
                    top: const Icon(Icons.stairs_outlined, size: 96, color: C.amber),
                    title: 'Wo startest du?',
                    body: 'Wähle dein Niveau. Du kannst es später jederzeit ändern.',
                    en: 'Pick your level. You can change it any time.',
                    extra: ListenableBuilder(
                      listenable: Store.i,
                      builder: (_, _) => Column(children: [
                        for (final (l, d) in [
                          ('B1', 'Ich kann einfache Gespräche führen'),
                          ('B2', 'Ich spreche schon recht flüssig'),
                          ('C1', 'Ich will nuanciert diskutieren'),
                        ])
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _Choice(
                              selected: Store.i.level == l,
                              leading: LevelChip(l),
                              title: d,
                              onTap: () => Store.i.update(() => Store.i.level = l),
                            ),
                          ),
                      ]),
                    ),
                  ),
                  _Page(
                    top: const Icon(Icons.nights_stay_outlined, size: 96, color: C.amber),
                    title: 'Deine Anrufzeiten',
                    body: 'Lena ruft dich standardmäßig dreimal am Abend an. Danach fragt Android nach Erlaubnis für '
                        'Benachrichtigungen, Wecker und Mikrofon – sonst kann sie nicht klingeln.',
                    en: 'Lena calls three times each evening. Allow notifications, alarms and the microphone so she can ring.',
                    extra: ListenableBuilder(
                      listenable: Store.i,
                      builder: (_, _) => Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
                        for (final t in Store.i.callTimes)
                          Chip(
                            avatar: const Icon(Icons.call, size: 16, color: C.green),
                            label: Text(fmtTime(t), style: const TextStyle(fontWeight: FontWeight.w700)),
                          ),
                        const Text('Änderbar in den Einstellungen', style: TextStyle(color: C.muted, fontSize: 12)),
                      ]),
                    ),
                  ),
                ],
              ),
            ),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i < _count; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: i == _page ? 22 : 8,
                  height: 8,
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(4), color: i == _page ? C.amber : C.line),
                ),
            ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  onPressed: _next,
                  child: Text(_page == _count - 1 ? (widget.replay ? 'Fertig' : 'Los geht\'s') : 'Weiter',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                ),
              ),
            ),
          ]),
        ),
      );
}

class _Page extends StatelessWidget {
  final Widget top;
  final String title, body, en;
  final Widget? extra;
  const _Page({required this.top, required this.title, required this.body, required this.en, this.extra});
  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
        children: [
          Center(child: top),
          const SizedBox(height: 28),
          Text(title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 14),
          Text(body, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, height: 1.45)),
          const SizedBox(height: 10),
          Text(en, textAlign: TextAlign.center, style: const TextStyle(color: C.muted, fontSize: 13, fontStyle: FontStyle.italic)),
          if (extra != null) ...[const SizedBox(height: 24), extra!],
        ],
      );
}

class _Steps extends StatelessWidget {
  const _Steps();
  @override
  Widget build(BuildContext context) => Column(children: [
        const _Step(Icons.ring_volume, C.green, 'Lena klingelt'),
        const _Step(Icons.record_voice_over, C.amber, 'Sie fragt, du antwortest'),
        const _Step(Icons.lightbulb_outline, C.blue, '„Hilfe“ zeigt eine Beispielantwort'),
        _Step(Icons.insights, C.levelColors['B1']!, 'Wörter & Fortschritt werden gespeichert'),
      ]);
}

class _Step extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;
  const _Step(this.icon, this.color, this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          CircleAvatar(radius: 18, backgroundColor: color.withValues(alpha: 0.18), child: Icon(icon, color: color, size: 20)),
          const SizedBox(width: 12),
          SizedBox(width: 220, child: Text(text, style: const TextStyle(fontSize: 15))),
        ]),
      );
}

class _Choice extends StatelessWidget {
  final bool selected;
  final Widget leading;
  final String title;
  final VoidCallback onTap;
  const _Choice({required this.selected, required this.leading, required this.title, required this.onTap});
  @override
  Widget build(BuildContext context) => Material(
        color: selected ? C.amber.withValues(alpha: 0.14) : C.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: selected ? C.amber : C.line),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              leading,
              const SizedBox(width: 12),
              Expanded(child: Text(title)),
              if (selected) const Icon(Icons.check_circle, color: C.amber),
            ]),
          ),
        ),
      );
}
