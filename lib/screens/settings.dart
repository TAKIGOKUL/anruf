import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../brain.dart';
import '../data.dart';
import '../services.dart';
import '../ui.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final _token = TextEditingController(text: Brain.i.hfToken);
  String _pick = Brain.i.installedId ?? brainModels.first.id;

  @override
  void initState() {
    super.initState();
    Translator.i.ready();
  }

  void _snack(String s) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));

  Future<void> _time() async {
    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: Store.i.callHour, minute: Store.i.callMinute));
    if (t == null) return;
    Store.i.update(() {
      Store.i.callHour = t.hour;
      Store.i.callMinute = t.minute;
    });
    await CallAlarm.i.schedule();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = Store.i;
    return Scaffold(
      appBar: AppBar(title: const Text('Einstellungen'), backgroundColor: C.bg),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
        // ── Daily call
        const _Head('Täglicher Anruf'),
        CardBox(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(children: [
            SwitchListTile(
              title: const Text('Lena ruft täglich an'),
              value: s.dailyCall,
              onChanged: (v) async {
                s.update(() => s.dailyCall = v);
                await CallAlarm.i.schedule();
                setState(() {});
              },
            ),
            ListTile(
              title: const Text('Uhrzeit'),
              trailing: Text('${s.callHour.toString().padLeft(2, '0')}:${s.callMinute.toString().padLeft(2, '0')}',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: C.amber)),
              onTap: _time,
            ),
            ListTile(
              title: const Text('Test-Anruf in 10 Sekunden'),
              subtitle: const Text('Sperre das Handy, um den Klingelbildschirm zu sehen.'),
              trailing: const Icon(Icons.ring_volume),
              onTap: () async {
                await CallAlarm.i.testRing();
                _snack('Lena ruft in 10 Sekunden an…');
              },
            ),
            ListTile(
              title: const Text('Berechtigungen prüfen'),
              subtitle: const Text('Benachrichtigungen, exakte Wecker, Vollbild-Anruf, Mikrofon'),
              trailing: const Icon(Icons.verified_user_outlined),
              onTap: () async {
                await CallAlarm.i.requestPermissions();
                await Permission.microphone.request();
                await CallAlarm.i.schedule();
                _snack('Erledigt. Fehlende Rechte bitte in den Systemeinstellungen erlauben.');
              },
            ),
          ]),
        ),
        // ── Voice
        const _Head('Stimme & Tempo'),
        CardBox(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Text('Sprechtempo'),
              const Spacer(),
              Text('${s.speed.toStringAsFixed(2)}×', style: const TextStyle(color: C.amber, fontWeight: FontWeight.w700)),
            ]),
            Slider(value: s.speed, min: 0.5, max: 1.5, divisions: 20, onChanged: (v) => setState(() => s.update(() => s.speed = v))),
            if (Voice.i.germanVoices.isNotEmpty) ...[
              const SizedBox(height: 4),
              DropdownButtonFormField<String>(
                initialValue: Voice.i.germanVoices.any((v) => v['name'] == s.voiceName) ? s.voiceName : null,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Deutsche Stimme', isDense: true),
                items: [
                  for (final v in Voice.i.germanVoices)
                    DropdownMenuItem(value: v['name'], child: Text('${v['name']}', overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) async {
                  s.update(() => s.voiceName = v);
                  await Voice.i.applyVoice();
                },
              ),
            ] else
              const Text('Keine deutsche Stimme gefunden: Installiere in den Android-Einstellungen unter „Sprachausgabe“ Deutsch.',
                  style: TextStyle(color: C.amber, fontSize: 13)),
            const SizedBox(height: 8),
            Row(children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.play_arrow),
                label: const Text('Probe hören'),
                onPressed: () => Voice.i.say('Hallo, ich bin Lena. Wie war dein Tag heute?'),
              ),
            ]),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Englische Untertitel standardmäßig'),
              value: s.showEnglish,
              onChanged: (v) => setState(() => s.update(() => s.showEnglish = v)),
            ),
          ]),
        ),
        // ── Offline translation
        const _Head('Offline-Übersetzung (Englisch → Deutsch)'),
        CardBox(
          child: ValueListenableBuilder(
            valueListenable: Translator.i.status,
            builder: (_, st, _) => Row(children: [
              Icon(st == 'ready' ? Icons.check_circle : Icons.download, color: st == 'ready' ? C.green : C.muted),
              const SizedBox(width: 12),
              Expanded(
                child: Text(switch (st) {
                  'ready' => 'Sprachpaket installiert (~30 MB)',
                  'downloading' => 'Wird heruntergeladen…',
                  'error' => 'Download fehlgeschlagen',
                  _ => 'Sprachpaket fehlt (~30 MB, einmalig)',
                }),
              ),
              if (st != 'ready')
                st == 'downloading'
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : FilledButton(onPressed: () => Translator.i.download(), child: const Text('Laden')),
            ]),
          ),
        ),
        // ── Offline AI
        const _Head('Lenas Gehirn: Offline-KI'),
        _brainCard(),
        const SizedBox(height: 24),
        Center(child: Text('Anruf · ${Content.i.vocab.length} Wörter · ${Content.i.scenarios.length} Szenarien', style: const TextStyle(color: C.muted, fontSize: 12))),
      ]),
    );
  }

  Widget _brainCard() => ValueListenableBuilder(
        valueListenable: Brain.i.state,
        builder: (_, st, _) {
          final installed = Brain.i.current;
          final pick = brainModels.firstWhere((m) => m.id == _pick);
          return CardBox(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text(
                'Ein kleines Sprachmodell läuft komplett auf dem Handy: Lena reagiert dann frei auf das, was du sagst, ohne Internet. '
                'Ohne Modell antwortet sie mit vorbereiteten Sätzen.',
                style: TextStyle(color: C.muted, fontSize: 13, height: 1.4),
              ),
              const SizedBox(height: 12),
              if (installed != null) ...[
                Row(children: [
                  const Icon(Icons.memory, color: C.green),
                  const SizedBox(width: 10),
                  Expanded(child: Text('${installed.name} · ${installed.size}', style: const TextStyle(fontWeight: FontWeight.w600))),
                  TextButton(
                    onPressed: st == 'downloading' ? null : () async => {await Brain.i.remove(), setState(() {})},
                    child: const Text('Entfernen', style: TextStyle(color: C.red)),
                  ),
                ]),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('KI-Antworten verwenden'),
                  value: Brain.i.enabled,
                  onChanged: (v) async {
                    Brain.i.enabled = v;
                    await Brain.i.savePrefs();
                    setState(() {});
                  },
                ),
              ] else ...[
                RadioGroup<String>(
                  groupValue: _pick,
                  onChanged: (v) => setState(() => _pick = v ?? _pick),
                  child: Column(children: [
                    for (final m in brainModels)
                      RadioListTile<String>(
                        contentPadding: EdgeInsets.zero,
                        value: m.id,
                        title: Text('${m.name} · ${m.size}'),
                        subtitle: Text(m.blurb, style: const TextStyle(fontSize: 12)),
                      ),
                  ]),
                ),
                if (pick.needsToken) ...[
                  TextField(
                    controller: _token,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Hugging Face Token (für Gemma nötig)',
                      helperText: 'huggingface.co → Settings → Access Tokens; Gemma-Lizenz vorher akzeptieren',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                if (st == 'downloading')
                  ValueListenableBuilder(
                    valueListenable: Brain.i.progress,
                    builder: (_, p, _) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Lade herunter… $p %  (WLAN empfohlen)', style: const TextStyle(fontSize: 13)),
                      const SizedBox(height: 6),
                      Bar(p / 100, color: C.amber, height: 6),
                    ]),
                  )
                else
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      icon: const Icon(Icons.download),
                      label: Text('${pick.name} herunterladen (${pick.size})'),
                      onPressed: () async {
                        if (pick.needsToken && _token.text.trim().isEmpty) {
                          _snack('Bitte zuerst einen Hugging Face Token eingeben.');
                          return;
                        }
                        Brain.i.hfToken = _token.text.trim();
                        await Brain.i.savePrefs();
                        final ok = await Brain.i.install(pick);
                        if (mounted) {
                          setState(() {});
                          _snack(ok ? 'Lena ist jetzt schlauer! 🧠' : 'Fehler: ${Brain.i.error ?? 'unbekannt'}');
                        }
                      },
                    ),
                  ),
                if (st == 'error' && Brain.i.error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(Brain.i.error!, style: const TextStyle(color: C.red, fontSize: 12)),
                  ),
              ],
            ]),
          );
        },
      );
}

class _Head extends StatelessWidget {
  final String t;
  const _Head(this.t);
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.fromLTRB(4, 20, 4, 8), child: Label(t));
}
