import 'package:anruf/data.dart';
import 'package:anruf/i18n.dart';
import 'package:anruf/natural_voice.dart';
import 'package:anruf/ui.dart';
import 'package:anruf/updater.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('exact sentence passes', () {
    final r = Verifier.compare('Ich habe heute lange gearbeitet.', 'ich habe heute lange gearbeitet');
    expect(r.passed, isTrue);
    expect(r.score, 1.0);
  });

  test('umlauts, ß and digits are normalised', () {
    expect(Verifier.compare('Ich wohne in der Straße Nummer 3.', 'ich wohne in der strasse nummer drei').passed, isTrue);
    expect(Verifier.compare('Mir geht es schlecht, ich muss zum Arzt.', 'mir geht es schlecht ich muss zum arzt').passed, isTrue);
  });

  test('small recognition slips are tolerated', () {
    expect(Verifier.compare('Ich hätte gern einen Termin.', 'ich hatte gern einen termin').passed, isTrue);
  });

  test('a different sentence fails and marks missed words', () {
    final r = Verifier.compare('Ich habe Kopfschmerzen seit gestern.', 'ich gehe morgen ins kino');
    expect(r.passed, isFalse);
    expect(r.targetHits.where((h) => !h).length, greaterThan(2));
  });

  test('next call picks the next evening slot, then tomorrow', () {
    final s = Store.i
      ..dailyCall = true
      ..callTimes = [19 * 60, 21 * 60, 23 * 60];
    expect(s.nextCall(DateTime(2026, 1, 5, 18, 30)), DateTime(2026, 1, 5, 19));
    expect(s.nextCall(DateTime(2026, 1, 5, 21, 0)), DateTime(2026, 1, 5, 23));
    expect(s.nextCall(DateTime(2026, 1, 5, 23, 10)), DateTime(2026, 1, 6, 19));
    expect(fmtTime(21 * 60 + 5), '21:05');
  });

  test('release tags map to build numbers', () {
    expect(Updater.buildFromTag('v1.1.42'), 42);
    expect(Updater.buildFromTag('nightly'), 0);
  });

  test('natural voice speaks sentence by sentence with a short first chunk', () {
    final c = NaturalVoice.chunks('Hallo! Wie geht es dir heute, nach diesem langen und anstrengenden Arbeitstag im Büro? Erzähl mal.');
    expect(c.length, greaterThanOrEqualTo(3));
    expect(c.first, 'Hallo!');
    expect(c.every((x) => x.trim().isNotEmpty), isTrue);
  });

  test('install failures name the real reason', () {
    Lang.i.value = 'en';
    expect(Updater.describeInstallStatus(-1, ''), isNull);
    expect(Updater.describeInstallStatus(4, 'INSTALL_FAILED_VERSION_DOWNGRADE'), contains('newer'));
    expect(Updater.describeInstallStatus(1, 'INSTALL_FAILED_UPDATE_INCOMPATIBLE: signatures do not match'), contains('different key'));
    expect(Updater.describeInstallStatus(2, 'blocked by Play Protect'), contains('Play Protect'));
    Lang.i.value = 'de';
  });

  testWidgets('the shimmering button still taps', (tester) async {
    var taps = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(child: Shimmer(child: FilledButton(onPressed: () => taps++, child: const Text('Üben')))))));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    await tester.tap(find.text('Üben'));
    expect(taps, 1);
  });
}
