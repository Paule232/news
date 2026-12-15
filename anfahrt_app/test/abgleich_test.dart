@Tags(["nas"])
library;

// Braucht den Test-FTP-Server auf 127.0.0.1:2121 (Benutzer arrivo / geheim).
// Start: flutter test --run-skipped test/abgleich_test.dart
import 'dart:io';

import 'package:anfahrt/abgleich/abgleicher.dart';
import 'package:anfahrt/abgleich/ablage.dart';
import 'package:anfahrt/abgleich/ftp.dart';
import 'package:anfahrt/model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const zugang = Zugang(host: '127.0.0.1', port: 2121, benutzer: 'arrivo', passwort: 'geheim', ordner: 'Arrivo', art: 'ftp');
  final schluessel = Krypto.neuerSchluessel();
  late Store a, b;

  setUpAll(() async {
    final ftp = await Ftp.verbinden('127.0.0.1', 'arrivo', 'geheim', port: 2121);
    // Testordner leeren
    for (final d in ['k', 'f']) {
      for (final n in await ftp.liste('/Arrivo/arrivo/$d')) {
        await ftp.loeschen('/Arrivo/arrivo/$d/$n');
      }
    }
    await ftp.loeschen('/Arrivo/arrivo/schluessel.bin');
    await ftp.trennen();
    a = await Store.ladenAus(Directory.systemTemp.createTempSync('handyA'));
    b = await Store.ladenAus(Directory.systemTemp.createTempSync('handyB'));
  });

  Abgleicher ab(Store s, [List<int>? k]) => Abgleicher(s, zugang, Krypto(k ?? schluessel));

  test('Neuer Klient mit Foto kommt verschlüsselt auf das andere Handy', () async {
    await ab(a).pruefen();
    final quelle = File('${Directory.systemTemp.createTempSync().path}/bild.jpg')..writeAsBytesSync(List.generate(300000, (i) => i % 251));
    final foto = await a.fotoUebernehmen(quelle.path, 'Eingang');
    await a.speichern(Klient(id: 'k1', anrede: 'Herr', name: 'Müller', kz: 'MÜL', adr: 'Lange Str. 32, 18375 Prerow', fotos: [foto], neu: false));

    final e1 = await ab(a).abgleichen();
    expect(e1.gesendet, 1);

    // Auf dem NAS steht nichts im Klartext
    final nas = Directory('/tmp/claude-0/s/628874580146/scratchpad/nas/Arrivo/arrivo');
    for (final f in nas.listSync(recursive: true).whereType<File>()) {
      final roh = String.fromCharCodes(f.readAsBytesSync());
      expect(roh.contains('Müller') || roh.contains('Prerow') || roh.contains('Lange'), isFalse, reason: f.path);
    }

    final e2 = await ab(b).abgleichen();
    expect(e2.geholt, 1);
    final k = b.finde('k1')!;
    expect(k.titel, 'Herr Müller');
    expect(k.fotos.single.datei, foto.datei);
    expect(b.fotoDatei(k.fotos.single).readAsBytesSync(), quelle.readAsBytesSync());

    expect((await ab(a).abgleichen()).nichts, isTrue);
    expect((await ab(b).abgleichen()).nichts, isTrue);
  });

  test('Änderung auf B kommt auf A an, ältere Dateien werden aufgeräumt', () async {
    await Future.delayed(const Duration(milliseconds: 5));
    final k = b.finde('k1')!.kopie()..klingel = 'Müller, 2. Klingel von oben';
    await b.speichern(k);
    expect((await ab(b).abgleichen()).gesendet, 1);
    expect((await ab(a).abgleichen()).geholt, 1);
    expect(a.finde('k1')!.klingel, 'Müller, 2. Klingel von oben');
    final dateien = Directory('/tmp/claude-0/s/628874580146/scratchpad/nas/Arrivo/arrivo/k').listSync();
    expect(dateien.length, 1);
  });

  test('Löschen auf A entfernt den Klienten auch auf B', () async {
    await Future.delayed(const Duration(milliseconds: 5));
    final k = a.finde('k1')!;
    await a.entfernen(k);
    await a.fotosLoeschen(k);
    expect((await ab(a).abgleichen()).gesendet, 1);
    final e = await ab(b).abgleichen();
    expect(e.geloescht, 1);
    expect(b.finde('k1'), isNull);
    expect((await ab(a).abgleichen()).nichts, isTrue);
  });

  test('Falscher Schlüssel wird erkannt', () async {
    final c = await Store.ladenAus(Directory.systemTemp.createTempSync('handyC'));
    await expectLater(ab(c, Krypto.neuerSchluessel()).pruefen(), throwsA(isA<SchluesselFalsch>()));
  });

  test('Falsches Passwort und nicht erreichbares NAS', () async {
    await expectLater(Ftp.verbinden('127.0.0.1', 'arrivo', 'falsch', port: 2121), throwsA(isA<AblageFehler>().having((f) => f.kennung, 'kennung', 'anmeldung')));
    final t = Stopwatch()..start();
    await expectLater(Ftp.verbinden('127.0.0.1', 'arrivo', 'geheim', port: 2199), throwsA(isA<AblageFehler>().having((f) => f.kennung, 'kennung', 'nicht_erreichbar')));
    expect(t.elapsed.inSeconds, lessThan(5));
  });
}
