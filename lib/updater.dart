import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data.dart';
import 'services.dart';
import 'ui.dart';
import 'i18n.dart';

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
      if (res.statusCode != 200) throw HttpException(L('GitHub antwortet mit ${res.statusCode}', 'GitHub answered ${res.statusCode}'));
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

  /// True when this release's APK is already downloaded in full, so the
  /// button can install straight away.
  Future<bool> isDownloaded(Release r) async {
    final file = File('${(await _dir()).path}/anruf-${r.version}.apk');
    return r.size > 0 && file.existsSync() && file.lengthSync() == r.size;
  }

  Future<Directory> _dir() async {
    final dir = Directory('${(await getTemporaryDirectory()).path}/updates');
    await dir.create(recursive: true);
    return dir;
  }

  /// Downloads the APK, or reuses one that is already complete. A broken
  /// connection resumes where it stopped (up to 4 tries), and the result is
  /// checked against the size GitHub reports, so a cut-off file is never
  /// handed to the installer.
  Future<File> download(Release r) async {
    final dir = await _dir();
    final file = File('${dir.path}/anruf-${r.version}.apk');
    for (final f in dir.listSync()) {
      if (f.path != file.path) {
        try {
          f.deleteSync();
        } catch (_) {}
      }
    }
    if (r.size > 0 && file.existsSync() && file.lengthSync() == r.size) return file;
    if (r.size > 0 && file.existsSync() && file.lengthSync() > r.size) file.deleteSync();
    progress.value = 0;
    try {
      Object? lastErr;
      for (var attempt = 0; attempt < 4; attempt++) {
        if (attempt > 0) await Future.delayed(Duration(seconds: 2 * attempt));
        try {
          await _fetch(r, file);
          final len = file.lengthSync();
          if (r.size > 0 && len != r.size) {
            if (len > r.size) file.deleteSync();
            throw HttpException(L('Download unvollständig', 'Download incomplete'));
          }
          return file;
        } on SocketException catch (e) {
          lastErr = e;
        } on TimeoutException catch (e) {
          lastErr = e;
        } on HttpException catch (e) {
          lastErr = e;
        } on HandshakeException catch (e) {
          lastErr = e;
        }
      }
      throw HttpException(L('Keine stabile Verbindung. Bitte später nochmal versuchen. ($lastErr)',
          'No stable connection. Please try again later. ($lastErr)'));
    } finally {
      progress.value = null;
    }
  }

  Future<void> _fetch(Release r, File file) async {
    final have = file.existsSync() ? file.lengthSync() : 0;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final req = await client.getUrl(Uri.parse(r.apkUrl));
      req.headers.set(HttpHeaders.userAgentHeader, 'anruf-app');
      if (have > 0) req.headers.set(HttpHeaders.rangeHeader, 'bytes=$have-');
      final res = await req.close().timeout(const Duration(seconds: 30));
      final resumed = res.statusCode == 206;
      if (res.statusCode == 416 && r.size > 0 && have == r.size) return; // already complete
      if (res.statusCode != 200 && !resumed) throw HttpException(L('Download fehlgeschlagen (${res.statusCode})', 'Download failed (${res.statusCode})'));
      final total = r.size > 0 ? r.size : (res.contentLength > 0 ? res.contentLength + (resumed ? have : 0) : 0);
      var got = resumed ? have : 0;
      final sink = file.openWrite(mode: resumed ? FileMode.append : FileMode.write);
      try {
        // A stalled connection (no data for 30 s) counts as broken and is retried.
        await for (final chunk in res.timeout(const Duration(seconds: 30))) {
          sink.add(chunk);
          got += chunk.length;
          if (total > 0) progress.value = (got / total).clamp(0.0, 1.0);
        }
      } finally {
        await sink.flush();
        await sink.close();
      }
    } finally {
      client.close(force: true);
    }
  }

  /// "same", "different" (signed with another key: Android will refuse it),
  /// "invalid" (not a readable APK for this app) or "unknown".
  Future<String> checkApk(File apk) async {
    try {
      return await _ch.invokeMethod<String>('checkApk', {'path': apk.path}) ?? 'unknown';
    } catch (_) {
      return 'unknown';
    }
  }

  Future<void> deleteDownload() async {
    try {
      await (await _dir()).delete(recursive: true);
    } catch (_) {}
  }

  /// Result of the last install attempt, reported by Android's package installer.
  final ValueNotifier<String?> installMessage = ValueNotifier(null);

  Future<bool> canInstall() async => await _ch.invokeMethod<bool>('canInstall') ?? true;
  Future<void> openInstallSettings() => _ch.invokeMethod('openInstallSettings');
  Future<void> install(File apk) async {
    _ch.setMethodCallHandler(_onNative);
    installMessage.value = null;
    await _ch.invokeMethod('install', {'path': apk.path});
  }

  Future<void> _onNative(MethodCall call) async {
    if (call.method != 'installStatus') return;
    final m = Map<String, dynamic>.from(call.arguments as Map);
    final status = m['status'] as int? ?? -99;
    if (status == 4) deleteDownload();
    installMessage.value = describeInstallStatus(status, '${m['message'] ?? ''}');
  }

  /// Plain words for PackageInstaller's status codes.
  static String? describeInstallStatus(int status, String detail) {
    final d = detail.toUpperCase();
    final why = detail.isEmpty ? '' : L(' (Android sagt: $detail)', ' (Android says: $detail)');
    if (status == -1) return null; // waiting for the user to confirm
    if (status == 0) return L('Update installiert.', 'Update installed.');
    if (status == 3) return L('Installation abgebrochen. Tippe nochmal, wenn du willst.', 'Install cancelled. Tap again whenever you like.');
    if (d.contains('DOWNGRADE')) {
      return L('Android lehnt das Update ab, weil deine installierte Version neuer ist.$why',
          'Android refused the update because the version you have installed is newer.$why');
    }
    if (status == 5 || d.contains('SIGNATURE') || d.contains('UPDATE_INCOMPATIBLE')) {
      return L(
          'Android lehnt das Update ab, weil es mit einem anderen Schlüssel signiert ist als deine App. '
              'Sichere deinen Fortschritt, deinstalliere Anruf und installiere die neue Version von der Release-Seite.$why',
          'Android refused the update because it is signed with a different key than your app. '
              'Back up your progress, uninstall Anruf and install the new version from the release page.$why');
    }
    return switch (status) {
      6 => L('Nicht genug Speicherplatz für das Update.$why', 'Not enough storage space for the update.$why'),
      7 => L('Dieses Update passt nicht zu deinem Handy.$why', 'This update is not compatible with your phone.$why'),
      4 => L('Android konnte die Update-Datei nicht verwenden. Tippe nochmal, um sie neu zu laden.$why',
          'Android could not use the update file. Tap again to download it again.$why'),
      2 => L('Android oder Play Protect hat die Installation blockiert.$why', 'Android or Play Protect blocked the install.$why'),
      _ => L('Installation fehlgeschlagen.$why', 'Install failed.$why'),
    };
  }
}

/// Progress backup to a file the user keeps (Downloads and/or the share sheet).
class Backup {
  static const _ch = MethodChannel('anruf/updater');

  /// Saves to Downloads (Android 10+) and opens the share sheet. Returns a message for the user.
  static Future<String> save() async {
    final text = Store.i.exportBackup();
    final d = DateTime.now();
    final name = 'anruf-backup-${d.year}${'${d.month}'.padLeft(2, '0')}${'${d.day}'.padLeft(2, '0')}.json';
    var saved = false;
    try {
      saved = await _ch.invokeMethod<bool>('saveToDownloads', {'name': name, 'text': text}) ?? false;
    } catch (_) {}
    try {
      await _ch.invokeMethod('shareFile', {'name': name, 'text': text, 'title': L('Fortschritt sichern', 'Back up progress')});
    } catch (_) {
      if (!saved) {
        await Clipboard.setData(ClipboardData(text: text));
        return L('Sicherung in die Zwischenablage kopiert.', 'Backup copied to the clipboard.');
      }
    }
    return saved
        ? L('Gesichert als $name im Download-Ordner.', 'Saved as $name in your Downloads folder.')
        : L('Speichere die Sicherung an einem Ort, den du wiederfindest.', 'Save the backup somewhere you can find it again.');
  }

  /// Lets the user pick a backup file and restores it. Returns a message, or null if cancelled.
  static Future<String?> restore() async {
    String? text;
    try {
      text = await _ch.invokeMethod<String>('pickFile');
    } catch (e) {
      return L('Datei konnte nicht gelesen werden.', 'Could not read the file.');
    }
    if (text == null) return null;
    if (!Store.i.importBackup(text)) return L('Das ist keine Anruf-Sicherung.', 'That is not an Anruf backup.');
    await CallAlarm.i.schedule();
    return L('Fortschritt wiederhergestellt.', 'Progress restored.');
  }
}

Future<void> openUrl(String url) async {
  try {
    await const MethodChannel('anruf/updater').invokeMethod('openUrl', {'url': url});
  } catch (_) {}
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

class _UpdateSheetState extends State<_UpdateSheet> with WidgetsBindingObserver {
  String? _msg;
  bool _busy = false;
  bool _keyMismatch = false;
  File? _apk; // downloaded and waiting for the install permission
  bool _waitingForPermission = false; // sent to settings before the download
  bool _ready = false; // the APK is already downloaded in full

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Updater.i.installMessage.addListener(_onInstall);
    Updater.i.isDownloaded(widget.r).then((v) {
      if (mounted) setState(() => _ready = v);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    Updater.i.installMessage.removeListener(_onInstall);
    super.dispose();
  }

  void _onInstall() {
    final m = Updater.i.installMessage.value;
    if (m == null || !mounted) return;
    setState(() {
      _msg = m;
      _busy = false;
    });
  }

  /// Back from "allow installs" in Android settings: carry on without a second tap.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || _busy) return;
    if (_apk != null) {
      _install(_apk!);
    } else if (_waitingForPermission) {
      _waitingForPermission = false;
      Updater.i.canInstall().then((ok) {
        if (ok && mounted) _go();
      });
    }
  }

  Future<void> _go() async {
    setState(() {
      _busy = true;
      _msg = null;
    });
    try {
      // Ask for the install permission first, so the trip to Android settings
      // happens before the download and nothing has to be fetched twice.
      if (!await Updater.i.canInstall()) {
        _waitingForPermission = true;
        if (mounted) {
          setState(() {
            _msg = L('Erlaube Anruf einmalig, Apps zu installieren, und komm dann zurück. Danach lädt und installiert es von selbst.',
                'Allow Anruf to install apps once, then come back. It downloads and installs by itself afterwards.');
            _busy = false;
          });
        }
        await Updater.i.openInstallSettings();
        return;
      }
      final apk = await Updater.i.download(widget.r);
      if (mounted) setState(() => _ready = true);
      final sig = await Updater.i.checkApk(apk);
      if (sig == 'invalid') {
        await Updater.i.deleteDownload();
        throw HttpException(L('Die Datei ist kein gültiges Anruf-Update.', 'The file is not a valid Anruf update.'));
      }
      if (sig == 'different') {
        if (mounted) {
          setState(() {
            _keyMismatch = true;
            _busy = false;
          });
        }
        return;
      }
      await _install(apk);
    } catch (e) {
      if (mounted) {
        setState(() {
          _msg = L('Das hat nicht geklappt: ', 'That didn\'t work: ') + '$e'.replaceFirst('HttpException: ', '');
          _busy = false;
        });
      }
    }
  }

  Future<void> _install(File apk) async {
    if (!await Updater.i.canInstall()) {
      _apk = apk;
      if (mounted) {
        setState(() {
          _msg = L('Erlaube Anruf einmalig, Apps zu installieren. Danach geht es von selbst weiter.',
              'Allow Anruf to install apps once. It carries on by itself afterwards.');
          _busy = false;
        });
      }
      await Updater.i.openInstallSettings();
      return;
    }
    _apk = null;
    if (mounted) {
      setState(() {
        _busy = true;
        _msg = L('Android fragt gleich, ob du das Update installieren willst.', 'Android will ask you to confirm the update.');
      });
    }
    try {
      await Updater.i.install(apk);
    } catch (e) {
      if (mounted) setState(() => _msg = '${L('Installation fehlgeschlagen', 'Install failed')}: $e');
    }
    // The installer's answer arrives through installMessage; don't leave the button locked.
    Future.delayed(const Duration(seconds: 4), () {
      if (mounted) setState(() => _busy = false);
    });
  }

  Future<void> _backup() async {
    final m = await Backup.save();
    if (mounted) setState(() => _msg = m);
  }

  Widget _mismatch() => Container(
        padding: const EdgeInsets.all(14),
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(color: C.amber.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
            L('Dieses Update ist mit einem neuen Schlüssel signiert, deshalb installiert Android es nicht über deine App.',
                'This update is signed with a new key, so Android won\'t install it over your app.'),
            style: const TextStyle(fontWeight: FontWeight.w600, height: 1.35),
          ),
          const SizedBox(height: 8),
          Text(
            L('1. Fortschritt sichern\n2. Anruf deinstallieren\n3. Neue Version von der Release-Seite installieren\n4. In den Einstellungen „Fortschritt wiederherstellen“ wählen',
                '1. Back up your progress\n2. Uninstall Anruf\n3. Install the new version from the release page\n4. Choose “Restore progress” in Settings'),
            style: const TextStyle(fontSize: 13, height: 1.5),
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.icon(onPressed: _backup, icon: const Icon(Icons.save_alt, size: 18), label: Text(L('Fortschritt sichern', 'Back up progress'))),
            OutlinedButton.icon(
              onPressed: () => openUrl(widget.r.pageUrl),
              icon: const Icon(Icons.open_in_new, size: 18),
              label: Text(L('Release-Seite', 'Release page')),
            ),
          ]),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final r = widget.r;
    final notes = r.notes.trim().isEmpty ? L('Verbesserungen und Fehlerbehebungen.', 'Improvements and fixes.') : r.notes.trim();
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
          Text(
              '${L('Installiert', 'Installed')}: ${appBuild == 0 ? L('Entwicklerversion', 'developer build') : appVersion} · Download ${r.sizeLabel}',
              style: const TextStyle(color: C.muted, fontSize: 13)),
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 200),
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
                      Text('${L('Lade herunter…', 'Downloading…')} ${(p * 100).round()} %', style: const TextStyle(fontSize: 13)),
                      const SizedBox(height: 6),
                      Bar(p, height: 6),
                    ]),
                  ),
          ),
          if (_keyMismatch) _mismatch(),
          if (_msg != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(_msg!, style: const TextStyle(color: C.amber, fontSize: 13))),
          if (!_keyMismatch)
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                icon: Icon(_ready ? Icons.system_update : Icons.download),
                label: Text(_busy
                    ? L('Bitte warten…', 'Please wait…')
                    : _ready
                        ? L('Installieren', 'Install')
                        : L('Herunterladen & installieren', 'Download & install')),
                onPressed: _busy ? null : _go,
              ),
            ),
          const SizedBox(height: 6),
          Text(L('Bei einem normalen Update bleibt dein Fortschritt erhalten. Unterbrochene Downloads laufen beim nächsten Tippen weiter.',
                  'A normal update keeps your progress. An interrupted download continues the next time you tap.'),
              style: const TextStyle(color: C.muted, fontSize: 12)),
        ]),
      ),
    );
  }
}
