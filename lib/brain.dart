import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_gemma/flutter_gemma.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Small on-device language models that run offline on budget phones
/// (CPU backend, ~0.3–0.6 GB). Lena uses one to react to what the learner
/// actually said; without a model she falls back to scripted lines.
class BrainModel {
  final String id, name, size, url, blurb;
  final ModelType type;
  final ModelFileType fileType;
  final bool needsToken;
  const BrainModel(this.id, this.name, this.size, this.url, this.blurb, this.type, this.fileType, {this.needsToken = false});
}

const brainModels = [
  BrainModel(
    'qwen3_06b',
    'Qwen3 0.6B',
    '586 MB',
    'https://huggingface.co/litert-community/Qwen3-0.6B/resolve/main/Qwen3-0.6B.litertlm',
    'Empfohlen: läuft auf günstigen Handys, gutes Deutsch, kein Konto nötig.',
    ModelType.qwen3,
    ModelFileType.litertlm,
  ),
  BrainModel(
    'gemma3_1b',
    'Gemma 3 1B',
    '555 MB',
    'https://huggingface.co/litert-community/Gemma3-1B-IT/resolve/main/gemma3-1b-it-int4.task',
    'Natürlicheres Deutsch. Braucht einen kostenlosen Hugging-Face-Token (Gemma-Lizenz akzeptieren).',
    ModelType.gemmaIt,
    ModelFileType.task,
    needsToken: true,
  ),
  BrainModel(
    'gemma3_270m',
    'Gemma 3 270M',
    '300 MB',
    'https://huggingface.co/litert-community/gemma-3-270m-it/resolve/main/gemma3-270m-it-q8.task',
    'Am leichtesten für sehr schwache Handys, aber einfachere Antworten. Braucht Hugging-Face-Token.',
    ModelType.gemmaIt,
    ModelFileType.task,
    needsToken: true,
  ),
];

class Brain {
  static final Brain i = Brain._();
  Brain._();

  /// idle | downloading | ready | loading | error
  final ValueNotifier<String> state = ValueNotifier('idle');
  final ValueNotifier<int> progress = ValueNotifier(0);
  String? error;

  String? installedId; // model the learner downloaded
  String hfToken = '';
  bool enabled = true;
  InferenceModel? _model;
  InferenceChat? _chat;
  bool _initDone = false;

  BrainModel? get current => brainModels.where((m) => m.id == installedId).firstOrNull;
  bool get available => enabled && current != null && state.value != 'downloading' && state.value != 'error';

  Future<void> init() async {
    final p = await SharedPreferences.getInstance();
    installedId = p.getString('brainModel');
    hfToken = p.getString('hfToken') ?? '';
    enabled = p.getBool('brainEnabled') ?? true;
    // Only spin up the native LLM runtime when a model is actually installed;
    // it is otherwise initialised lazily on first install/warm-up.
    if (installedId != null) await _ensureInit();
    if (current != null) state.value = 'ready';
  }

  Future<void> _ensureInit() async {
    if (_initDone) return;
    await FlutterGemma.initialize(huggingFaceToken: hfToken.isEmpty ? null : hfToken);
    _initDone = true;
  }

  Future<void> savePrefs() async {
    final p = await SharedPreferences.getInstance();
    if (installedId == null) {
      await p.remove('brainModel');
    } else {
      await p.setString('brainModel', installedId!);
    }
    await p.setString('hfToken', hfToken);
    await p.setBool('brainEnabled', enabled);
  }

  /// Downloads (once) and activates a model. Also used on every app start to
  /// re-activate the installed model, since the plugin does not persist that.
  Future<bool> install(BrainModel m) async {
    await _ensureInit();
    await unload();
    state.value = 'downloading';
    progress.value = 0;
    error = null;
    try {
      await FlutterGemma.installModel(modelType: m.type, fileType: m.fileType)
          .fromNetwork(m.url, token: m.needsToken && hfToken.isNotEmpty ? hfToken : null)
          .withProgress((p) => progress.value = p)
          .install();
      installedId = m.id;
      await savePrefs();
      state.value = 'ready';
      return true;
    } catch (e) {
      error = '$e';
      state.value = 'error';
      return false;
    }
  }

  Future<void> remove() async {
    final m = current;
    await unload();
    if (m != null) {
      try {
        final file = m.url.split('/').last;
        await FlutterGemma.uninstallModel(file.substring(0, file.lastIndexOf('.')));
      } catch (_) {}
    }
    installedId = null;
    await savePrefs();
    state.value = 'idle';
  }

  /// Loads the model into memory. Called when a call starts (during the
  /// ringing/intro) so the first reply is quick.
  Future<bool> warmUp() async {
    final m = current;
    if (!enabled || m == null) return false;
    if (_chat != null) return true;
    try {
      state.value = 'loading';
      await _ensureInit();
      if (!FlutterGemma.hasActiveModel()) {
        // Already on disk → install() only re-activates it, no download.
        await FlutterGemma.installModel(modelType: m.type, fileType: m.fileType)
            .fromNetwork(m.url, token: m.needsToken && hfToken.isNotEmpty ? hfToken : null)
            .install();
      }
      _model = await FlutterGemma.getActiveModel(maxTokens: 1024, preferredBackend: PreferredBackend.cpu);
      _chat = await _model!.createChat(temperature: 0.7, topK: 40, topP: 0.9, modelType: m.type, isThinking: false);
      state.value = 'ready';
      return true;
    } catch (e) {
      error = '$e';
      state.value = 'error';
      return false;
    }
  }

  Future<void> unload() async {
    _chat = null;
    try {
      await _model?.close();
    } catch (_) {}
    _model = null;
  }

  Future<String?> _ask(String prompt, {Duration timeout = const Duration(seconds: 9)}) async {
    if (!enabled || current == null) return null;
    if (_chat == null && !await warmUp()) return null;
    try {
      await _chat!.clearHistory(); // one-shot prompts keep it fast on weak CPUs
      final suffix = current!.type == ModelType.qwen3 ? ' /no_think' : '';
      await _chat!.addQueryChunk(Message.text(text: '$prompt$suffix', isUser: true));
      final r = await _chat!.generateChatResponse().timeout(timeout);
      if (r is TextResponse) return _clean(r.token);
    } catch (e) {
      debugPrint('brain: $e');
      try {
        await _chat?.stopGeneration();
      } catch (_) {}
    }
    return null;
  }

  static String? _clean(String raw) {
    var s = raw.replaceAll(RegExp(r'<think>[\s\S]*?</think>', multiLine: true), '').replaceAll(RegExp(r'</?think>'), '');
    s = s.replaceAll(RegExp(r'^\s*(Lena|Antwort|Answer)\s*:\s*', caseSensitive: false), '');
    s = s.replaceAll(RegExp(r'[*_#`"“”„]'), '').replaceAll(RegExp(r'\s+'), ' ').trim();
    // Keep at most 3 sentences so it stays a natural phone turn.
    final sentences = RegExp(r'[^.!?]+[.!?]?').allMatches(s).map((m) => m.group(0)!.trim()).where((x) => x.isNotEmpty).toList();
    s = sentences.take(3).join(' ');
    if (s.length < 3 || RegExp(r'\b(the|you|learner|sentence)\b', caseSensitive: false).hasMatch(s)) return null;
    return s;
  }

  static const _levelStyle = {
    'B1': 'simple everyday German (CEFR B1): short sentences, common words',
    'B2': 'natural German at CEFR B2: varied connectors, some Konjunktiv II',
    'C1': 'idiomatic, nuanced German at CEFR C1',
  };

  /// Lena's reaction to the learner inside a role-play scenario.
  Future<String?> react({
    required String level,
    required String role,
    required String asked,
    required String answer,
    required bool freeSpeech,
  }) =>
      _ask('You are Lena, a warm German native speaker on a phone call, helping a learner practise. '
          'Role-play: $role\n'
          'You said: "$asked"\n'
          'The learner answered: "$answer"\n'
          'Reply ONLY in ${_levelStyle[level]}, in character, max 2 short sentences: react specifically to what the learner said. '
          'If the answer is in English or shows they are confused, encourage them kindly and give one simple German example answer. '
          'Do not ask a new question.'
          '${freeSpeech ? ' If the learner made a clear grammar mistake, begin with "Kleiner Tipp:" and the corrected sentence.' : ''}');

  /// Free small talk ("Wie war dein Tag?"): react and ask one follow-up.
  Future<String?> chat({required String level, required String asked, required String answer, required bool lastRound}) =>
      _ask('You are Lena, a friendly German woman from Berlin, calling your friend (a German learner) in the evening. Use "du".\n'
          'You said: "$asked"\n'
          'Your friend answered: "$answer"\n'
          'Reply ONLY in ${_levelStyle[level]}, max 3 short sentences. React warmly to one concrete detail they mentioned. '
          'If they asked you something, answer it briefly first (you live in Berlin-Kreuzberg, you are a graphic designer). '
          'If they made a clear mistake, repeat their sentence correctly once, starting with "Kleiner Tipp:". Never lecture.'
          '${lastRound ? ' Then say that now you want to practise something together.' : ' Then ask ONE short follow-up question about it.'}');
}
