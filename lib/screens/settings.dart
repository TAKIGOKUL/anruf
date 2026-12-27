import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../brain.dart';
import '../data.dart';
import '../natural_voice.dart';
import '../services.dart';
import '../ui.dart';
import '../updater.dart';
import 'welcome.dart';
import '../i18n.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final _token = TextEditingController(text: Brain.i.hfToken);
  bool _checking = false;

  Future<void> _checkUpdate() async {
    setState(() => _checking = true);
    final r = await Updater.i.check();
    if (!mounted) return;
    setState(() => _checking = false);
    if (r != null) {
      showUpdateSheet(context, r);
    } else {
      _snack(Updater.i.lastError ?? L('Du hast schon die neueste Version.', 'You already have the latest version.'));
    }
  }

  Widget _naturalVoice() => ValueListenableBuilder<String>(
        valueListenable: NaturalVoice.i.status,
        builder: (_, st, _) {
          final s = Store.i;
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.auto_awesome, color: C.amber, size: 20),
              const SizedBox(width: 8),
              Expanded(child: Text(L('Natürliche Stimme (Supertonic)', 'Natural voice (Supertonic)'), style: TextStyle(fontWeight: FontWeight.w600))),
              if (st == 'ready')
                TextButton(
                  onPressed: () async {
                    await NaturalVoice.i.remove();
                    s.update(() => s.voiceEngine = 'system');
                    setState(() {});
                  },
                  child: Text(L('Entfernen', 'Remove'), style: TextStyle(color: C.red)),
                ),
            ]),
            const SizedBox(height: 4),
            Text(
              L('Optional: eine menschlich klingende Frauenstimme, die offline auf dem Handy läuft. '
                  'Einmaliger Download, danach ohne Internet.',
                  'Optional: a human-sounding female voice that runs offline on your phone. One download, then no internet needed.'),
              style: TextStyle(color: C.muted, fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 10),
            if (st == 'downloading' || st == 'extracting')
              ValueListenableBuilder<double>(
                valueListenable: NaturalVoice.i.progress,
                builder: (_, p, _) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(st == 'extracting' ? L('Wird entpackt…', 'Unpacking…') : L('Lade herunter… ${(p * 100).round()} %  (WLAN empfohlen)', 'Downloading… ${(p * 100).round()} %  (Wi-Fi recommended)'),
                      style: const TextStyle(fontSize: 13)),
                  const SizedBox(height: 6),
                  st == 'extracting' ? const LinearProgressIndicator() : Bar(p, color: C.amber, height: 6),
                ]),
              )
            else if (st != 'ready') ...[
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  icon: const Icon(Icons.download),
                  label: Text(L('Natürliche Stimme laden (${NaturalVoice.sizeLabel})', 'Download natural voice (${NaturalVoice.sizeLabel})')),
                  onPressed: () async {
                    final ok = await NaturalVoice.i.download();
                    if (!mounted) return;
                    if (ok) {
                      s.update(() => s.voiceEngine = 'natural');
                      _snack(L('Lena hat jetzt eine natürliche Stimme.', 'Lena now has a natural voice.'));
                    } else {
                      _snack(L('Download fehlgeschlagen: ', 'Download failed: ') + (NaturalVoice.i.error ?? L('unbekannt', 'unknown')));
                    }
                    setState(() {});
                  },
                ),
              ),
              if (st == 'error' && NaturalVoice.i.error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(NaturalVoice.i.error!, style: const TextStyle(color: C.red, fontSize: 12)),
                ),
            ] else ...[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(L('Natürliche Stimme verwenden', 'Use natural voice')),
                subtitle: Text(L('Aus = Systemstimme (schneller, weniger natürlich)', 'Off = system voice (faster, less natural)')),
                value: s.voiceEngine == 'natural',
                onChanged: (v) => setState(() => s.update(() => s.voiceEngine = v ? 'natural' : 'system')),
              ),
              if (s.voiceEngine == 'natural')
                RadioGroup<String>(
                  groupValue: Voice.i.naturalStyle.id,
                  onChanged: (v) {
                    if (v == null) return;
                    setState(() => s.update(() => s.naturalVoiceId = v));
                    final st = naturalVoices.firstWhere((x) => x.id == v);
                    NaturalVoice.i.say('Hallo, ich bin Lena. Schön, dich zu hören!', sid: st.sid, speed: s.speed);
                  },
                  child: Column(children: [
                    for (final v in naturalVoices)
                      RadioListTile<String>(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: v.id,
                        title: Text(v.name),
                        subtitle: Text(v.blurb, style: const TextStyle(fontSize: 12)),
                      ),
                  ]),
                ),
            ],
          ]);
        },
      );
  String _pick = Brain.i.installedId ?? brainModels.first.id;

  @override
  void initState() {
    super.initState();
    Translator.i.ready();
  }

  void _snack(String s) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));

  Future<void> _editTime(int? index) async {
    final s = Store.i;
    final cur = index == null ? (s.callTimes.isEmpty ? 20 * 60 : (s.callTimes.last + 60) % (24 * 60)) : s.callTimes[index];
    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: cur ~/ 60, minute: cur % 60));
    if (t == null) return;
    final m = t.hour * 60 + t.minute;
    if (s.callTimes.contains(m) && (index == null || s.callTimes[index] != m)) {
      _snack(L('Um ${fmtTime(m)} ruft Lena schon an.', 'Lena already calls at ${fmtTime(m)}.'));
      return;
    }
    s.update(() {
      final list = [...s.callTimes];
      if (index == null) {
        list.add(m);
      } else {
        list[index] = m;
      }
      list.sort();
      s.callTimes = list;
    });
    await CallAlarm.i.schedule();
    setState(() {});
  }

  Future<void> _setTimes(List<int> times) async {
    Store.i.update(() => Store.i.callTimes = [...times]..sort());
    await CallAlarm.i.schedule();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = Store.i;
    return Scaffold(
      appBar: AppBar(title: Text(L('Einstellungen', 'Settings')), backgroundColor: C.bg),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
        // ── Daily call
        _Head(L('Anrufe am Abend', 'Evening calls')),
        CardBox(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(children: [
            SwitchListTile(
              title: Text(L('Lena ruft täglich an', 'Lena calls every day')),
              subtitle: Text(L('Bis zu 5 Anrufe pro Tag. Tippe auf eine Uhrzeit, um sie zu ändern.', 'Up to 5 calls a day. Tap a time to change it.')),
              value: s.dailyCall,
              onChanged: (v) async {
                s.update(() => s.dailyCall = v);
                await CallAlarm.i.schedule();
                setState(() {});
              },
            ),
            SwitchListTile(
              title: Text(L('Wörter-Erinnerung', 'Vocabulary reminder')),
              subtitle: Text(L('Jeden Tag eine Stunde vor dem ersten Anruf: kurz Karteikarten üben.', 'Every day, an hour before the first call: a quick flashcard session.')),
              value: s.vocabReminder,
              onChanged: (v) async {
                s.update(() => s.vocabReminder = v);
                setState(() {});
                await CallAlarm.i.scheduleVocab();
              },
            ),
            for (var i = 0; i < s.callTimes.length; i++)
              ListTile(
                leading: const Icon(Icons.schedule, color: C.muted),
                title: Text(L('${i + 1}. Anruf', 'Call ${i + 1}'), style: const TextStyle(color: C.muted, fontSize: 14)),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(fmtTime(s.callTimes[i]), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: C.amber)),
                  if (s.callTimes.length > 1)
                    IconButton(
                      tooltip: L('Entfernen', 'Remove'),
                      icon: const Icon(Icons.close, size: 18, color: C.muted),
                      onPressed: () => _setTimes([...s.callTimes]..removeAt(i)),
                    ),
                ]),
                onTap: () => _editTime(i),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Wrap(spacing: 8, children: [
                if (s.callTimes.length < Store.maxCalls)
                  TextButton.icon(icon: const Icon(Icons.add), label: Text(L('Anrufzeit hinzufügen', 'Add call time')), onPressed: () => _editTime(null)),
                TextButton(
                  onPressed: () => _setTimes(Store.defaultCallTimes),
                  child: Text(L('Standard: 19, 21, 23 Uhr', 'Default: 7, 9 and 11 pm')),
                ),
              ]),
            ),
            ListTile(
              title: Text(L('Test-Anruf in 10 Sekunden', 'Test call in 10 seconds')),
              subtitle: Text(L('Sperre das Handy, um den Klingelbildschirm zu sehen.', 'Lock your phone to see the ringing screen.')),
              trailing: const Icon(Icons.ring_volume),
              onTap: () async {
                await CallAlarm.i.testRing();
                _snack(L('Lena ruft in 10 Sekunden an…', 'Lena calls in 10 seconds…'));
              },
            ),
            ListTile(
              title: Text(L('Berechtigungen prüfen', 'Check permissions')),
              subtitle: Text(L('Benachrichtigungen, exakte Wecker, Vollbild-Anruf, Mikrofon', 'Notifications, exact alarms, full-screen call, microphone')),
              trailing: const Icon(Icons.verified_user_outlined),
              onTap: () async {
                await CallAlarm.i.requestPermissions();
                await Permission.microphone.request();
                await CallAlarm.i.schedule();
                _snack(L('Erledigt. Fehlende Rechte bitte in den Systemeinstellungen erlauben.', 'Done. Please allow any missing permissions in system settings.'));
              },
            ),
          ]),
        ),
        // ── Voice
        _Head(L('Stimme & Tempo', 'Voice & speed')),
        CardBox(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text(L('Sprechtempo', 'Speaking speed')),
              const Spacer(),
              Text('${s.speed.toStringAsFixed(2)}×', style: const TextStyle(color: C.amber, fontWeight: FontWeight.w700)),
            ]),
            Slider(value: s.speed, min: 0.5, max: 1.5, divisions: 20, onChanged: (v) => setState(() => s.update(() => s.speed = v))),
            if (Voice.i.germanVoices.isNotEmpty) ...[
              const SizedBox(height: 4),
              DropdownButtonFormField<String>(
                initialValue: Voice.i.germanVoices.any((v) => v['name'] == s.voiceName) ? s.voiceName : null,
                isExpanded: true,
                decoration: InputDecoration(labelText: L('Deutsche Stimme', 'German voice'), isDense: true),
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
              Text(L('Keine deutsche Stimme gefunden: Installiere in den Android-Einstellungen unter „Sprachausgabe“ Deutsch.', 'No German voice found: install German under “Text-to-speech” in Android settings.'),
                  style: TextStyle(color: C.amber, fontSize: 13)),
            const SizedBox(height: 8),
            Row(children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.play_arrow),
                label: Text(L('Probe hören', 'Play sample')),
                onPressed: () => Voice.i.say('Hallo, ich bin Lena. Wie war dein Tag heute? Erzähl mir ein bisschen davon.'),
              ),
            ]),
            const Divider(height: 28),
            _naturalVoice(),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(L('Englische Untertitel standardmäßig', 'English subtitles by default')),
              value: s.showEnglish,
              onChanged: (v) => setState(() => s.update(() => s.showEnglish = v)),
            ),
          ]),
        ),
        // ── App
        _Head(L('App', 'App')),
        CardBox(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(children: [
            ValueListenableBuilder<double?>(
              valueListenable: Updater.i.progress,
              builder: (_, p, _) => ListTile(
                leading: const Icon(Icons.system_update),
                title: Text(L('Nach Updates suchen', 'Check for updates')),
                subtitle: Text(appBuild == 0 ? L('Version $appVersion (lokaler Build)', 'Version $appVersion (local build)') : 'Version $appVersion'),
                trailing: _checking ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : null,
                onTap: _checking ? null : _checkUpdate,
              ),
            ),
            ListTile(
              leading: const Icon(Icons.school_outlined),
              title: Text(L('Einführung wiederholen', 'Replay introduction')),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WelcomeScreen(replay: true))),
            ),
            ListTile(
              leading: const Icon(Icons.save_alt),
              title: Text(L('Fortschritt sichern', 'Back up progress')),
              subtitle: Text(L('Als Datei, z. B. vor einer Neuinstallation', 'As a file, e.g. before reinstalling')),
              onTap: () async {
                final m = await Backup.save();
                if (mounted) _snack(m);
              },
            ),
            ListTile(
              leading: const Icon(Icons.settings_backup_restore),
              title: Text(L('Fortschritt wiederherstellen', 'Restore progress')),
              onTap: () async {
                final m = await Backup.restore();
                if (m != null && mounted) {
                  setState(() {});
                  _snack(m);
                }
              },
            ),
          ]),
        ),
        // ── Offline translation
        _Head(L('Offline-Übersetzung (Englisch → Deutsch)', 'Offline translation (English → German)')),
        CardBox(
          child: ValueListenableBuilder(
            valueListenable: Translator.i.status,
            builder: (_, st, _) => Row(children: [
              Icon(st == 'ready' ? Icons.check_circle : Icons.download, color: st == 'ready' ? C.green : C.muted),
              const SizedBox(width: 12),
              Expanded(
                child: Text(switch (st) {
                  'ready' => L('Sprachpaket installiert (~30 MB)', 'Language pack installed (~30 MB)'),
                  'downloading' => L('Wird heruntergeladen…', 'Downloading…'),
                  'error' => L('Download fehlgeschlagen', 'Download failed'),
                  _ => L('Sprachpaket fehlt (~30 MB, einmalig)', 'Language pack missing (~30 MB, one-time)'),
                }),
              ),
              if (st != 'ready')
                st == 'downloading'
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : FilledButton(onPressed: () => Translator.i.download(), child: Text(L('Laden', 'Download'))),
            ]),
          ),
        ),
        // ── Offline AI
        _Head(L('Lenas Gehirn: Offline-KI', 'Lena\'s brain: offline AI')),
        _brainCard(),
        const SizedBox(height: 24),
        Center(child: Text(L('Anruf · ${Content.i.vocab.length} Wörter · ${Content.i.scenarios.length} Szenarien', 'Anruf · ${Content.i.vocab.length} words · ${Content.i.scenarios.length} scenarios'), style: const TextStyle(color: C.muted, fontSize: 12))),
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
              Text(
                L('Ein kleines Sprachmodell läuft komplett auf dem Handy: Lena reagiert dann frei auf das, was du sagst, ohne Internet. '
                    'Ohne Modell antwortet sie mit vorbereiteten Sätzen.',
                    'A small language model runs entirely on your phone, so Lena reacts freely to what you say, with no internet. '
                    'Without a model she answers with prepared sentences.'),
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
                    child: Text(L('Entfernen', 'Remove'), style: TextStyle(color: C.red)),
                  ),
                ]),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(L('KI-Antworten verwenden', 'Use AI replies')),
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
                    decoration: InputDecoration(
                      labelText: L('Hugging Face Token (für Gemma nötig)', 'Hugging Face token (needed for Gemma)'),
                      helperText: L('huggingface.co → Settings → Access Tokens; Gemma-Lizenz vorher akzeptieren', 'huggingface.co → Settings → Access Tokens; accept the Gemma licence first'),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                if (st == 'downloading')
                  ValueListenableBuilder(
                    valueListenable: Brain.i.progress,
                    builder: (_, p, _) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(L('Lade herunter… $p %  (WLAN empfohlen)', 'Downloading… $p %  (Wi-Fi recommended)'), style: const TextStyle(fontSize: 13)),
                      const SizedBox(height: 6),
                      Bar(p / 100, color: C.amber, height: 6),
                    ]),
                  )
                else
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      icon: const Icon(Icons.download),
                      label: Text(L('${pick.name} herunterladen (${pick.size})', 'Download ${pick.name} (${pick.size})')),
                      onPressed: () async {
                        if (pick.needsToken && _token.text.trim().isEmpty) {
                          _snack(L('Bitte zuerst einen Hugging Face Token eingeben.', 'Please enter a Hugging Face token first.'));
                          return;
                        }
                        Brain.i.hfToken = _token.text.trim();
                        await Brain.i.savePrefs();
                        final ok = await Brain.i.install(pick);
                        if (mounted) {
                          setState(() {});
                          _snack(ok ? L('Lena ist jetzt schlauer! 🧠', 'Lena is smarter now! 🧠') : L('Fehler: ', 'Error: ') + (Brain.i.error ?? L('unbekannt', 'unknown')));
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
