import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'data.dart';
import 'natural_voice.dart';

// ───────────────────────── Voice: German TTS + STT ─────────────────────────

class Voice {
  static final Voice i = Voice._();
  Voice._();

  final FlutterTts _tts = FlutterTts();
  final SpeechToText _stt = SpeechToText();
  bool _sttReady = false;
  String _sttLocale = 'de_DE';
  List<Map<String, String>> germanVoices = [];
  final ValueNotifier<bool> speaking = ValueNotifier(false);

  Future<void> init() async {
    await _tts.setLanguage('de-DE');
    await _tts.awaitSpeakCompletion(true);
    _tts.setStartHandler(() => speaking.value = true);
    _tts.setCompletionHandler(() => speaking.value = false);
    _tts.setCancelHandler(() => speaking.value = false);
    _tts.setErrorHandler((_) => speaking.value = false);
    try {
      final all = await _tts.getVoices as List? ?? [];
      germanVoices = [
        for (final v in all)
          if ('${v['locale']}'.toLowerCase().startsWith('de'))
            {'name': '${v['name']}', 'locale': '${v['locale']}'}
      ];
      germanVoices.sort((a, b) => a['name']!.compareTo(b['name']!));
    } catch (_) {}
    await applyVoice();
  }

  Future<void> applyVoice() async {
    final name = Store.i.voiceName;
    final v = germanVoices.where((v) => v['name'] == name).firstOrNull ??
        germanVoices.where((v) => v['locale']!.toLowerCase().contains('de-de') && !v['name']!.contains('network')).firstOrNull;
    if (v != null) await _tts.setVoice(v);
  }

  bool get useNatural => Store.i.voiceEngine == 'natural' && NaturalVoice.i.status.value == 'ready';

  NaturalVoiceStyle get naturalStyle =>
      naturalVoices.where((v) => v.id == Store.i.naturalVoiceId).firstOrNull ?? naturalVoices.first;

  /// Speaks German and completes when done. Uses the optional Supertonic voice
  /// when it is installed and switched on, else the phone's TTS.
  /// Android TTS: rate 0.5 is natural speed.
  Future<void> say(String text, {double? speed}) async {
    await stop();
    final sp = speed ?? Store.i.speed;
    if (useNatural) {
      speaking.value = true;
      final ok = await NaturalVoice.i.say(text, sid: naturalStyle.sid, speed: sp.clamp(0.5, 1.5).toDouble());
      speaking.value = false;
      if (ok) return;
    }
    await _tts.setSpeechRate((0.5 * sp).clamp(0.1, 1.0));
    await _tts.speak(text);
  }

  Future<void> stop() async {
    await NaturalVoice.i.stop();
    await _tts.stop();
    speaking.value = false;
  }

  Future<bool> ensureMic() async {
    if (!(await Permission.microphone.request()).isGranted) return false;
    if (!_sttReady) {
      _sttReady = await _stt.initialize(onError: (_) {}, onStatus: (_) {});
      if (_sttReady) {
        final locales = await _stt.locales();
        final de = locales.where((l) => l.localeId.toLowerCase().replaceAll('-', '_') == 'de_de').firstOrNull ??
            locales.where((l) => l.localeId.toLowerCase().startsWith('de')).firstOrNull;
        if (de != null) _sttLocale = de.localeId;
      }
    }
    return _sttReady;
  }

  /// Listens once in German. Calls [onPartial] while the learner talks and
  /// completes with the final transcript ('' if nothing was understood).
  Future<String> listen({void Function(String)? onPartial, void Function(double)? onLevel}) async {
    if (!await ensureMic()) return '';
    await stop();
    final done = Completer<String>();
    var last = '';
    void finish() {
      if (!done.isCompleted) done.complete(last);
    }

    _stt.statusListener = (s) {
      if (s == SpeechToText.doneStatus || s == SpeechToText.notListeningStatus) {
        Future.delayed(const Duration(milliseconds: 300), finish);
      }
    };
    _stt.errorListener = (_) => finish();
    await _stt.listen(
      onResult: (SpeechRecognitionResult r) {
        last = r.recognizedWords;
        onPartial?.call(last);
        if (r.finalResult) finish();
      },
      onSoundLevelChange: onLevel,
      listenOptions: SpeechListenOptions(
        localeId: _sttLocale,
        partialResults: true,
        listenMode: ListenMode.dictation,
        pauseFor: Duration(seconds: Store.i.level == 'B1' ? 5 : 4), // room to think mid-sentence
        listenFor: const Duration(seconds: 40),
        cancelOnError: true,
      ),
    );
    return done.future;
  }

  Future<void> stopListening() => _stt.stop();
  Future<void> cancelListening() => _stt.cancel();
}

// ───────────────────────── On-device EN → DE translation ─────────────────────────

class Translator {
  static final Translator i = Translator._();
  Translator._();

  final _mgr = OnDeviceTranslatorModelManager();
  final _tr = OnDeviceTranslator(sourceLanguage: TranslateLanguage.english, targetLanguage: TranslateLanguage.german);
  final _back = OnDeviceTranslator(sourceLanguage: TranslateLanguage.german, targetLanguage: TranslateLanguage.english);
  final ValueNotifier<String> status = ValueNotifier('unknown'); // unknown|missing|downloading|ready|error

  Future<bool> ready() async {
    final ok = await _mgr.isModelDownloaded(TranslateLanguage.german.bcpCode);
    status.value = ok ? 'ready' : 'missing';
    return ok;
  }

  Future<bool> download() async {
    status.value = 'downloading';
    try {
      final ok = await _mgr.downloadModel(TranslateLanguage.german.bcpCode, isWifiRequired: false);
      status.value = ok ? 'ready' : 'error';
      return ok;
    } catch (_) {
      status.value = 'error';
      return false;
    }
  }

  Future<String> toGerman(String english) async {
    if (status.value != 'ready' && !await ready()) {
      if (!await download()) throw Exception('Übersetzungsmodell konnte nicht geladen werden');
    }
    return _tr.translateText(english.trim());
  }

  /// Subtitles for lines Lena improvises (no-throw; null if unavailable).
  Future<String?> toEnglish(String german) async {
    try {
      if (status.value != 'ready' && !await ready()) return null;
      return await _back.translateText(german.trim());
    } catch (_) {
      return null;
    }
  }
}

// ───────────────────────── Evening "incoming calls" (3× by default) ─────────────────────────

typedef CallTap = void Function(bool answeredDirectly);

class CallAlarm {
  static final CallAlarm i = CallAlarm._();
  CallAlarm._();

  static const _id = 1900; // ids 1900..1909: one per daily call time
  static const _testId = 1950;
  final plugin = FlutterLocalNotificationsPlugin();
  CallTap? onTap;
  VoidCallback? onVocab; // the vocabulary reminder was tapped
  bool launchedByVocab = false;
  static const _vocabId = 1960;

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  /// Returns true when the app was cold-started by the call notification.
  Future<bool> init() async {
    tzdata.initializeTimeZones();
    try {
      tz.setLocalLocation(tz.getLocation((await FlutterTimezone.getLocalTimezone()).identifier));
    } catch (_) {}
    await plugin.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')),
      onDidReceiveNotificationResponse: (r) {
        if (r.payload == 'vocab') return onVocab?.call();
        if (r.actionId == 'decline') return;
        onTap?.call(r.actionId == 'answer');
      },
    );
    final launch = await plugin.getNotificationAppLaunchDetails();
    if (launch?.notificationResponse?.payload == 'vocab') {
      launchedByVocab = launch?.didNotificationLaunchApp ?? false;
      return false;
    }
    return (launch?.didNotificationLaunchApp ?? false) && launch?.notificationResponse?.actionId != 'decline';
  }

  Future<void> requestPermissions() async {
    await _android?.requestNotificationsPermission();
    if (!(await _android?.canScheduleExactNotifications() ?? true)) {
      await _android?.requestExactAlarmsPermission();
    }
    await _android?.requestFullScreenIntentPermission();
  }

  NotificationDetails get _details => NotificationDetails(
        android: AndroidNotificationDetails(
          'anruf_call_v1',
          'Täglicher Anruf',
          channelDescription: 'Lena ruft dich abends für dein Deutschtraining an.',
          importance: Importance.max,
          priority: Priority.max,
          category: AndroidNotificationCategory.call,
          fullScreenIntent: true,
          ongoing: true,
          autoCancel: true,
          timeoutAfter: 60000,
          playSound: true,
          sound: const UriAndroidNotificationSound('content://settings/system/ringtone'),
          audioAttributesUsage: AudioAttributesUsage.notificationRingtone,
          enableVibration: true,
          vibrationPattern: Int64List.fromList([0, 1000, 800, 1000, 800, 1000]),
          additionalFlags: Int32List.fromList([4]), // FLAG_INSISTENT: keep ringing
          actions: const [
            AndroidNotificationAction('decline', 'Ablehnen', cancelNotification: true),
            AndroidNotificationAction('answer', 'Annehmen', showsUserInterface: true, cancelNotification: true),
          ],
        ),
      );

  static const _bodies = [
    'Eingehender Anruf – dein Deutschtraining',
    'Lena ruft wieder an – kurz quatschen?',
    'Letzter Anruf für heute – fünf Minuten Deutsch?',
  ];

  /// Schedules one repeating daily call per entry in Store.callTimes.
  Future<void> schedule() async {
    for (var k = 0; k < 10; k++) {
      await plugin.cancel(id: _id + k);
    }
    await scheduleVocab();
    if (!Store.i.dailyCall) return;
    final now = tz.TZDateTime.now(tz.local);
    final exact = await _android?.canScheduleExactNotifications() ?? false;
    final times = Store.i.callTimes.take(Store.maxCalls).toList();
    for (var k = 0; k < times.length; k++) {
      var at = tz.TZDateTime(tz.local, now.year, now.month, now.day, times[k] ~/ 60, times[k] % 60);
      if (!at.isAfter(now)) at = at.add(const Duration(days: 1));
      await plugin.zonedSchedule(
        id: _id + k,
        scheduledDate: at,
        notificationDetails: _details,
        androidScheduleMode: exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
        title: 'Lena 📞',
        body: _bodies[k % _bodies.length],
        matchDateTimeComponents: DateTimeComponents.time,
      );
    }
  }

  /// One quiet daily reminder to practise words, an hour before the first call.
  Future<void> scheduleVocab() async {
    final reviewCount = Store.i.words.values.where((w) => !w.learned && w.seen > 0).length;
    await plugin.cancel(id: _vocabId);
    if (!Store.i.vocabReminder) return;
    final first = Store.i.callTimes.isEmpty ? 19 * 60 : Store.i.callTimes.first;
    final minutes = (first - 60).clamp(0, 24 * 60 - 1);
    final now = tz.TZDateTime.now(tz.local);
    var at = tz.TZDateTime(tz.local, now.year, now.month, now.day, minutes ~/ 60, minutes % 60);
    if (!at.isAfter(now)) at = at.add(const Duration(days: 1));
    await plugin.zonedSchedule(
      id: _vocabId,
      scheduledDate: at,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails('anruf_vocab_v1', 'Wörter-Erinnerung',
            channelDescription: 'Eine kurze tägliche Erinnerung, Wörter zu üben.', importance: Importance.defaultImportance, autoCancel: true),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      title: 'Wörter üben 📚',
      body: reviewCount > 0
          ? '$reviewCount Wörter aus deinen Anrufen warten. Zwei Minuten Karteikarten?'
          : 'Zwei Minuten Karteikarten vor Lenas Anruf?',
      payload: 'vocab',
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  /// Rings in 10 seconds, to test the call on the lock screen.
  Future<void> testRing() async {
    final at = tz.TZDateTime.now(tz.local).add(const Duration(seconds: 10));
    await plugin.zonedSchedule(
      id: _testId,
      scheduledDate: at,
      notificationDetails: _details,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      title: 'Lena 📞',
      body: 'Testanruf',
    );
  }
}
