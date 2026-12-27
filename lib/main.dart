import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'brain.dart';
import 'data.dart';
import 'natural_voice.dart';
import 'screens/call.dart';
import 'screens/notes.dart';
import 'screens/progress.dart';
import 'screens/today.dart';
import 'screens/vocab.dart';
import 'screens/welcome.dart';
import 'services.dart';
import 'ui.dart';
import 'updater.dart';
import 'i18n.dart';

final navKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Prefs, word lists (parsed off the UI thread) and the alarm plugin load in parallel.
  final r = await Future.wait<Object?>([Store.i.load(), Content.i.load(), CallAlarm.i.init(), Lang.i.load()]);
  final launchedByCall = r[2] as bool;
  CallAlarm.i.onTap = (answered) => openCall(answered: answered);
  CallAlarm.i.onVocab = openDailyFlashcards;
  runApp(AnrufApp(launchedByCall: launchedByCall));
  Voice.i.init();
  Brain.i.init();
  NaturalVoice.i.installed();
  _firstRun();
  Updater.i.autoCheck();
}

/// Opens the incoming-call screen (or the call directly when "Annehmen" was tapped).
void openCall({bool answered = false}) {
  final nav = navKey.currentState;
  if (nav == null) return;
  nav.push(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => answered ? const CallScreen() : const IncomingCallScreen(),
  ));
}

/// From the vocabulary reminder: the Words tab with today's flashcards on top.
void openDailyFlashcards() {
  homeTab.value = 1;
  final ctx = navKey.currentContext;
  final set = dailyPracticeSet();
  if (ctx != null && set.isNotEmpty) openFlashcards(ctx, set, L('Üben', 'Practise'));
}

class AnrufApp extends StatefulWidget {
  final bool launchedByCall;
  const AnrufApp({super.key, required this.launchedByCall});
  @override
  State<AnrufApp> createState() => _AnrufAppState();
}

class _AnrufAppState extends State<AnrufApp> {
  late bool _onboarded = Store.i.onboarded;
  // Write pending settings to disk whenever the app goes to the background.
  late final _life = AppLifecycleListener(onHide: Store.i.flush, onPause: Store.i.flush, onDetach: Store.i.flush);

  @override
  void initState() {
    super.initState();
    _life;
    if (widget.launchedByCall) WidgetsBinding.instance.addPostFrameCallback((_) => openCall());
    if (CallAlarm.i.launchedByVocab && _onboarded) WidgetsBinding.instance.addPostFrameCallback((_) => openDailyFlashcards());
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Anruf',
        debugShowCheckedModeBanner: false,
        navigatorKey: navKey,
        theme: buildTheme(),
        home: _onboarded || widget.launchedByCall
            ? const HomeShell()
            : WelcomeScreen(onDone: () => setState(() => _onboarded = true)),
      );
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  static const pages = [TodayScreen(), VocabScreen(), ProgressScreen(), NotesScreen()];

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: Lang.i,
        // Keyed by language so every tab redraws its text when the switch is flipped.
        builder: (_, lang, _) => ValueListenableBuilder(
        valueListenable: homeTab,
        builder: (_, tab, _) => Scaffold(
        body: SafeArea(child: KeyedSubtree(key: ValueKey(lang), child: IndexedStack(index: tab, children: pages))),
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (i) => homeTab.value = i,
          destinations: [
            NavigationDestination(icon: Icon(Icons.call_outlined), selectedIcon: Icon(Icons.call), label: L('Heute', 'Today')),
            NavigationDestination(icon: Icon(Icons.menu_book_outlined), selectedIcon: Icon(Icons.menu_book), label: L('Wörter', 'Words')),
            NavigationDestination(icon: Icon(Icons.insights_outlined), selectedIcon: Icon(Icons.insights), label: L('Fortschritt', 'Progress')),
            NavigationDestination(icon: Icon(Icons.edit_note_outlined), selectedIcon: Icon(Icons.edit_note), label: L('Notizen', 'Notes')),
          ],
        ),
      ),
      ),
      );
}

/// People who used the app before the welcome tour existed skip it; new users
/// get permissions asked at the end of the tour instead of on a cold start.
Future<void> _firstRun() async {
  final p = await SharedPreferences.getInstance();
  if (Store.i.onboarded && p.getBool('permsAsked') != true) {
    await CallAlarm.i.requestPermissions();
    await Voice.i.ensureMic();
  }
  await p.setBool('permsAsked', true);
  await CallAlarm.i.schedule();
}
