import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ui.dart';

/// Set by the GitHub Actions build (--dart-define). Local builds report 0 ("dev").
const appBuild = int.fromEnvironment('BUILD_NUMBER');
const appVersion = String.fromEnvironment('BUILD_NAME', defaultValue: 'dev');
const updateRepo = 'TAKIGOKUL/anruf';

class Release {
  final int build;
  final String version, tag, notes, apkUrl, pageUrl;
  final int size;
  const Release(this.build, this.version, this.tag, this.notes, this.apkUrl, this.pageUrl, this.size);
  String get sizeLabel => '${(size / 1e6).toStringAsFixed(0)} MB';
}

/// Checks the repo's GitHub Releases for a newer APK, downloads it and hands
/// it to Android's package installer.
class Updater {
  static final Updater i = Updater._();
  Updater._();

  static const _ch = MethodChannel('anruf/updater');
  final ValueNotifier<Release?> available = ValueNotifier(null);
  final ValueNotifier<double?> progress = ValueNotifier(null); // null = idle
  String? lastError;

  /// Build number from a tag like "v1.1.42" (last number).
  static int buildFromTag(String tag) => int.tryParse(RegExp(r'(\d+)$').firstMatch(tag)?.group(1) ?? '') ?? 0;

  Future<Release?> latest() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    try {
      final req = await client.getUrl(Uri.parse('https://api.github.com/repos/$updateRepo/releases/latest'));
      req.headers
        ..set(HttpHeaders.acceptHeader, 'application/vnd.github+json')
        ..set(HttpHeaders.userAgentHeader, 'anruf-app');
      final res = await req.close().timeout(const Duration(seconds: 20));
      final body = await res.transform(utf8.decoder).join();
      if (res.statusCode == 404) return null; // no release published yet
      if (res.statusCode != 200) throw HttpException('GitHub antwortet mit ${res.statusCode}');
      final j = jsonDecode(body) as Map<String, dynamic>;
      final assets = [for (final a in (j['assets'] as List? ?? [])) a as Map<String, dynamic>];
      final apks = assets.where((a) => '${a['name']}'.endsWith('.apk')).toList();
      if (apks.isEmpty) return null;
      final apk = apks.firstWhere((a) => '${a['name']}'.contains('arm64'), orElse: () => apks.first);
      final tag = '${j['tag_name']}';
      return Release(
        buildFromTag(tag),
        tag.startsWith('v') ? tag.substring(1) : tag,
        tag,
        '${j['body'] ?? ''}',
        '${apk['browser_download_url']}',
        '${j['html_url']}',
        (apk['size'] as num? ?? 0).toInt(),
      );
    } finally {
      client.close(force: true);
    }
  }

  /// Returns the release if it is newer than this build (dev builds: any release).
  Future<Release?> check() async {
    lastError = null;
    try {
      final r = await latest();
      final newer = r != null && r.build > appBuild ? r : null;
      available.value = newer;
      final p = await SharedPreferences.getInstance();
      await p.setInt('updateCheckedAt', DateTime.now().millisecondsSinceEpoch);
      return newer;
    } catch (e) {
      lastError = '$e';
      return null;
    }
  }

  /// Quiet background check, at most every 12 hours. Only release builds check.
  Future<void> autoCheck() async {
    if (appBuild == 0) return;
    final p = await SharedPreferences.getInstance();
    final last = p.getInt('updateCheckedAt') ?? 0;
    if (DateTime.now().millisecondsSinceEpoch - last < const Duration(hours: 12).inMilliseconds) return;
    await check();
  }

  Future<File> download(Release r) async {
    final dir = Directory('${(await getTemporaryDirectory()).path}/updates');
    await dir.create(recursive: true);
    for (final f in dir.listSync()) {
      try {
        f.deleteSync();
      } catch (_) {}
    }
    final file = File('${dir.path}/anruf-${r.version}.apk');
    final client = HttpClient();
    progress.value = 0;
    try {
      final req = await client.getUrl(Uri.parse(r.apkUrl));
      req.headers.set(HttpHeaders.userAgentHeader, 'anruf-app');
      final res = await req.close();
      if (res.statusCode != 200) throw HttpException('Download fehlgeschlagen (${res.statusCode})');
      final total = res.contentLength > 0 ? res.contentLength : r.size;
      var got = 0;
      final sink = file.openWrite();
      await for (final chunk in res) {
        sink.add(chunk);
        got += chunk.length;
        if (total > 0) progress.value = got / total;
      }
      await sink.close();
      return file;
    } finally {
      client.close(force: true);
      progress.value = null;
    }
  }

  Future<bool> canInstall() async => await _ch.invokeMethod<bool>('canInstall') ?? true;
  Future<void> openInstallSettings() => _ch.invokeMethod('openInstallSettings');
  Future<void> install(File apk) => _ch.invokeMethod('install', {'path': apk.path});
}

/// Bottom sheet: what's new + download & install with progress.
Future<void> showUpdateSheet(BuildContext context, Release r) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: C.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _UpdateSheet(r),
    );

class _UpdateSheet extends StatefulWidget {
  final Release r;
  const _UpdateSheet(this.r);
  @override
  State<_UpdateSheet> createState() => _UpdateSheetState();
}

class _UpdateSheetState extends State<_UpdateSheet> {
  String? _msg;
  bool _busy = false;

  Future<void> _go() async {
    setState(() {
      _busy = true;
      _msg = null;
    });
    try {
      final apk = await Updater.i.download(widget.r);
      if (!await Updater.i.canInstall()) {
        setState(() => _msg = 'Erlaube Anruf einmalig, Apps zu installieren, und tippe dann erneut auf „Installieren“.');
        await Updater.i.openInstallSettings();
        setState(() => _busy = false);
        return;
      }
      await Updater.i.install(apk);
      if (mounted) setState(() => _msg = 'Android fragt jetzt, ob du das Update installieren willst.');
    } catch (e) {
      if (mounted) setState(() => _msg = 'Das hat nicht geklappt: $e');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.r;
    final notes = r.notes.trim().isEmpty ? 'Verbesserungen und Fehlerbehebungen.' : r.notes.trim();
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.system_update, color: C.amber),
            const SizedBox(width: 10),
            Expanded(child: Text('Update ${r.version}', style: Theme.of(context).textTheme.titleLarge)),
          ]),
          const SizedBox(height: 4),
          Text('Installiert: ${appBuild == 0 ? 'Entwicklerversion' : appVersion} · Download ${r.sizeLabel}',
              style: const TextStyle(color: C.muted, fontSize: 13)),
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 220),
            child: SingleChildScrollView(child: Text(notes, style: const TextStyle(height: 1.4, fontSize: 13.5))),
          ),
          const SizedBox(height: 16),
          ValueListenableBuilder(
            valueListenable: Updater.i.progress,
            builder: (_, p, _) => p == null
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Lade herunter… ${(p * 100).round()} %', style: const TextStyle(fontSize: 13)),
                      const SizedBox(height: 6),
                      Bar(p, height: 6),
                    ]),
                  ),
          ),
          if (_msg != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(_msg!, style: const TextStyle(color: C.amber, fontSize: 13))),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              icon: const Icon(Icons.download),
              label: Text(_busy ? 'Bitte warten…' : 'Herunterladen & installieren'),
              onPressed: _busy ? null : _go,
            ),
          ),
          const SizedBox(height: 6),
          const Text('Deine Fortschritte bleiben beim Update erhalten.', style: TextStyle(color: C.muted, fontSize: 12)),
        ]),
      ),
    );
  }
}
