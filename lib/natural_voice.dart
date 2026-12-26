import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:archive/archive_io.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

/// One of Supertonic 3's preset female voice styles.
class NaturalVoiceStyle {
  final String id, name, blurb;
  final int sid; // speaker id inside voice.bin (0–4 are the female styles F1–F5)
  const NaturalVoiceStyle(this.id, this.name, this.sid, this.blurb);
}

const naturalVoices = [
  NaturalVoiceStyle('f1', 'Lena · warm', 0, 'Ruhig und freundlich (empfohlen)'),
  NaturalVoiceStyle('f3', 'Lena · sanft', 2, 'Etwas tiefer und weich'),
  NaturalVoiceStyle('f4', 'Lena · klar', 3, 'Deutlich und lebhaft'),
  NaturalVoiceStyle('f2', 'Lena · hell', 1, 'Hell und energisch'),
  NaturalVoiceStyle('f5', 'Lena · tief', 4, 'Tiefe, entspannte Stimme'),
];

/// Optional upgrade: Supertonic 3 (Supertone, MIT/OpenRAIL) running fully on
/// the phone through sherpa-onnx. ~130 MB download, ~145 MB on disk.
///
/// Latency: synthesis runs in its own long-lived isolate so the UI never
/// stutters, and text is spoken sentence by sentence: while sentence N plays,
/// sentence N+1 is already being generated. The first chunk is kept short so
/// Lena starts talking quickly, and the model is warmed up when a call rings.
class NaturalVoice {
  static final NaturalVoice i = NaturalVoice._();
  NaturalVoice._();

  static const modelName = 'sherpa-onnx-supertonic-3-tts-int8-2026-05-11';
  static const modelUrl = 'https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/$modelName.tar.bz2';
  static const sizeLabel = '130 MB';

  /// missing | downloading | extracting | ready | error
  final ValueNotifier<String> status = ValueNotifier('missing');
  final ValueNotifier<double> progress = ValueNotifier(0);
  final ValueNotifier<bool> speaking = ValueNotifier(false);
  String? error;

  // Mix with other audio instead of taking audio focus, so Lena's voice does
  // not pause music or another app's call on the phone.
  late final _player = AudioPlayer()..setAudioContext(AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build());
  SendPort? _worker;
  Isolate? _isolate;
  Future<bool>? _starting;
  final _pending = <int, Completer<String?>>{};
  int _reqId = 0, _token = 0;
  Timer? _idle;
  String? _dir;

  Future<String> _modelDir() async {
    _dir ??= '${(await getApplicationSupportDirectory()).path}/voices';
    return _dir!;
  }

  Future<String> get _modelPath async => '${await _modelDir()}/$modelName';

  Future<bool> installed() async {
    final ok = await File('${await _modelPath}/vocoder.int8.onnx').exists() && await File('${await _modelPath}/voice.bin').exists();
    if (status.value != 'downloading' && status.value != 'extracting') status.value = ok ? 'ready' : 'missing';
    return ok;
  }

  // ───────────── download + unpack ─────────────

  Future<bool> download() async {
    if (status.value == 'downloading' || status.value == 'extracting') return false;
    error = null;
    status.value = 'downloading';
    progress.value = 0;
    final dir = await _modelDir();
    await Directory(dir).create(recursive: true);
    final archive = File('$dir/$modelName.tar.bz2.part');
    final client = HttpClient();
    try {
      final res = await (await client.getUrl(Uri.parse(modelUrl))).close();
      if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}');
      final total = res.contentLength;
      var got = 0;
      final sink = archive.openWrite();
      await for (final chunk in res) {
        sink.add(chunk);
        got += chunk.length;
        if (total > 0) progress.value = got / total;
      }
      await sink.close();
      status.value = 'extracting';
      final src = archive.path, out = dir;
      // Streams through bzip2 + tar on disk, in the background.
      await Isolate.run(() => extractFileToDisk(src, out, throwOnError: true), debugName: 'unpack-voice');
      await archive.delete();
      final ok = await installed();
      if (!ok) throw Exception('Stimme unvollständig entpackt');
      return true;
    } catch (e) {
      error = '$e';
      status.value = 'error';
      try {
        if (await archive.exists()) await archive.delete();
      } catch (_) {}
      return false;
    } finally {
      client.close(force: true);
    }
  }

  Future<void> remove() async {
    await unload();
    try {
      await Directory(await _modelPath).delete(recursive: true);
    } catch (_) {}
    status.value = 'missing';
  }

  // ───────────── synthesis worker ─────────────

  /// Loads the model in the background isolate (~1–2 s) and runs one tiny
  /// synthesis so the first real sentence is fast.
  Future<bool> warmUp() async {
    final ok = await _ensureWorker();
    if (ok) unawaited(_synth('Hallo.', 0, 1.0));
    return ok;
  }

  Future<bool> _ensureWorker() {
    _touch();
    if (_worker != null) return Future.value(true);
    return _starting ??= _start().whenComplete(() => _starting = null);
  }

  Future<bool> _start() async {
    if (!await installed()) return false;
    final model = await _modelPath;
    final tmp = (await getTemporaryDirectory()).path;
    final rx = ReceivePort();
    final ready = Completer<bool>();
    rx.listen((msg) {
      if (msg is SendPort) {
        _worker = msg;
      } else if (msg is List && msg.first == 'ready') {
        if (!ready.isCompleted) ready.complete(msg[1] == true);
        if (msg[1] != true) error = '${msg[2]}';
      } else if (msg is List && msg.first == 'done') {
        _pending.remove(msg[1])?.complete(msg[2] as String?);
      }
    });
    final threads = max(1, min(4, Platform.numberOfProcessors ~/ 2));
    _isolate = await Isolate.spawn(_workerMain, [rx.sendPort, model, tmp, threads], debugName: 'supertonic');
    final ok = await ready.future.timeout(const Duration(seconds: 40), onTimeout: () => false);
    if (!ok) await unload();
    return ok;
  }

  static void _workerMain(List args) {
    final out = args[0] as SendPort;
    final d = args[1] as String, tmp = args[2] as String;
    final threads = args[3] as int;
    final rx = ReceivePort();
    out.send(rx.sendPort);
    sherpa.OfflineTts? tts;
    try {
      sherpa.initBindings();
      tts = sherpa.OfflineTts(sherpa.OfflineTtsConfig(
        model: sherpa.OfflineTtsModelConfig(
          supertonic: sherpa.OfflineTtsSupertonicModelConfig(
            durationPredictor: '$d/duration_predictor.int8.onnx',
            textEncoder: '$d/text_encoder.int8.onnx',
            vectorEstimator: '$d/vector_estimator.int8.onnx',
            vocoder: '$d/vocoder.int8.onnx',
            ttsJson: '$d/tts.json',
            unicodeIndexer: '$d/unicode_indexer.bin',
            voiceStyle: '$d/voice.bin',
          ),
          numThreads: threads,
          debug: false,
        ),
      ));
      out.send(['ready', true]);
    } catch (e) {
      out.send(['ready', false, '$e']);
      return;
    }
    var n = 0;
    rx.listen((msg) {
      final m = msg as List;
      if (m.first == 'quit') {
        tts?.free();
        rx.close();
        return;
      }
      // ['say', id, text, sid, speed]
      String? path;
      try {
        final audio = tts!.generateWithConfig(
          text: m[2] as String,
          config: sherpa.OfflineTtsGenerationConfig(
            sid: m[3] as int,
            speed: m[4] as double,
            numSteps: 4, // 4 flow steps: near-full quality at ~0.1× real time on desktop
            silenceScale: 0.15,
            extra: const {'lang': 'de'},
          ),
        );
        if (audio.samples.isNotEmpty) {
          path = '$tmp/lena_${n++ % 6}.wav';
          if (!sherpa.writeWave(filename: path, samples: audio.samples, sampleRate: audio.sampleRate)) path = null;
        }
      } catch (_) {
        path = null;
      }
      out.send(['done', m[1], path]);
    });
  }

  Future<String?> _synth(String text, int sid, double speed) async {
    if (!await _ensureWorker()) return null;
    final id = ++_reqId;
    final c = Completer<String?>();
    _pending[id] = c;
    _worker!.send(['say', id, text, sid, speed]);
    return c.future;
  }

  /// Unloads the model after two quiet minutes to give the memory back.
  void _touch() {
    _idle?.cancel();
    _idle = Timer(const Duration(minutes: 2), () {
      if (!speaking.value) unload();
    });
  }

  Future<void> unload() async {
    _idle?.cancel();
    _worker?.send(['quit']);
    _worker = null;
    _isolate?.kill(priority: Isolate.beforeNextEvent);
    _isolate = null;
    for (final c in _pending.values) {
      if (!c.isCompleted) c.complete(null);
    }
    _pending.clear();
  }

  // ───────────── speaking ─────────────

  /// Splits text into short chunks: sentences, and a long first sentence is
  /// cut at a comma so playback can start sooner.
  static List<String> chunks(String text) {
    final parts = RegExp(r'[^.!?…]+[.!?…]*["“”»«]?').allMatches(text).map((m) => m.group(0)!.trim()).where((s) => s.isNotEmpty).toList();
    if (parts.isEmpty) return [text];
    final first = parts.first;
    if (first.length > 70) {
      final comma = first.indexOf(',', 20);
      if (comma > 0 && comma < first.length - 10) {
        parts
          ..removeAt(0)
          ..insertAll(0, [first.substring(0, comma + 1).trim(), first.substring(comma + 1).trim()]);
      }
    }
    return parts;
  }

  /// Speaks [text]; completes when everything was said (or [stop] was called).
  /// Returns false if the voice could not be used, so the caller can fall back.
  Future<bool> say(String text, {required int sid, double speed = 1.0}) async {
    await stop();
    final token = ++_token;
    _stopSignal = Completer<void>();
    final stopped = _stopSignal.future;
    final parts = chunks(text);
    if (!await _ensureWorker()) return false;
    speaking.value = true;
    try {
      // Pipeline: always keep the next chunk generating while one plays.
      Future<String?> next = _synth(parts.first, sid, speed);
      for (var k = 0; k < parts.length; k++) {
        final path = await next;
        if (token != _token) return true;
        if (k + 1 < parts.length) next = _synth(parts[k + 1], sid, speed);
        if (path == null) {
          if (k == 0) return false; // nothing played: let the system voice take over
          continue;
        }
        final done = _player.onPlayerComplete.first;
        await _player.play(DeviceFileSource(path));
        await Future.any([done, stopped]);
        if (token != _token) return true;
      }
      return true;
    } catch (_) {
      return false;
    } finally {
      if (token == _token) speaking.value = false;
      _touch();
    }
  }

  Completer<void> _stopSignal = Completer<void>();

  Future<void> stop() async {
    _token++;
    if (!_stopSignal.isCompleted) _stopSignal.complete();
    speaking.value = false;
    try {
      await _player.stop();
    } catch (_) {}
  }
}
