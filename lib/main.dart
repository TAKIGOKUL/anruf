import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'brain.dart';
import 'data.dart';
import 'screens/call.dart';
import 'screens/notes.dart';
import 'screens/progress.dart';
import 'screens/today.dart';
import 'screens/vocab.dart';
import 'services.dart';
import 'ui.dart';

final navKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Store.i.load();
  await Content.i.load();
  final launchedByCall = await CallAlarm.i.init();
  CallAlarm.i.onTap = (answered) => openCall(answered: answered);
  runApp(AnrufApp(launchedByCall: launchedByCall));
  Voice.i.init();
  Brain.i.init();
  _firstRun();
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

class AnrufApp extends StatefulWidget {
  final bool launchedByCall;
  const AnrufApp({super.key, required this.launchedByCall});
  @override
  State<AnrufApp> createState() => _AnrufAppState();
}

class _AnrufAppState extends State<AnrufApp> {
  @override
  void initState() {
    super.initState();
    if (widget.launchedByCall) WidgetsBinding.instance.addPostFrameCallback((_) => openCall());
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Anruf',
        debugShowCheckedModeBanner: false,
        navigatorKey: navKey,
        theme: buildTheme(),
        home: const HomeShell(),
      );
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int tab = 0;
  static const pages = [TodayScreen(), VocabScreen(), ProgressScreen(), NotesScreen()];

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(child: IndexedStack(index: tab, children: pages)),
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (i) => setState(() => tab = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.call_outlined), selectedIcon: Icon(Icons.call), label: 'Heute'),
            NavigationDestination(icon: Icon(Icons.menu_book_outlined), selectedIcon: Icon(Icons.menu_book), label: 'Wörter'),
            NavigationDestination(icon: Icon(Icons.insights_outlined), selectedIcon: Icon(Icons.insights), label: 'Fortschritt'),
            NavigationDestination(icon: Icon(Icons.edit_note_outlined), selectedIcon: Icon(Icons.edit_note), label: 'Notizen'),
          ],
        ),
      );
}

/// Ask for everything the 7 pm call needs once, on the very first launch.
Future<void> _firstRun() async {
  final p = await SharedPreferences.getInstance();
  if (p.getBool('permsAsked') != true) {
    await CallAlarm.i.requestPermissions();
    await Voice.i.ensureMic();
    await p.setBool('permsAsked', true);
  }
  await CallAlarm.i.schedule();
}
