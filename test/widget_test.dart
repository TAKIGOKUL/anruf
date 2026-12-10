import 'package:anruf/data.dart';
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
}
