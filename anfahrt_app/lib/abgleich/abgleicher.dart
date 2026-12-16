import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../model.dart';
import 'ablage.dart';

class SchluesselFalsch implements Exception {
  @override
  String toString() => 'Der Teamschlüssel passt nicht zu den Daten auf dem NAS.';
}

/// AES-256-GCM. Aufbau einer Datei: „ARV1“ + 12 Byte Nonce + Geheimtext + 16 Byte Prüfwert.
class Krypto {
  Krypto(List<int> schluessel) : _key = SecretKey(schluessel) {
    if (schluessel.length != 32) throw ArgumentError('Schlüssel muss 32 Byte haben');
  }
  final SecretKey _key;
  static final _algo = AesGcm.with256bits();
  static const _kopf = [0x41, 0x52, 0x56, 0x31]; // ARV1

  static List<int> neuerSchluessel() => SecretKeyData.random(length: 32).bytes;

  Future<Uint8List> zu(List<int> klar) async {
    final box = await _algo.encrypt(klar, secretKey: _key);
    return Uint8List.fromList([..._kopf, ...box.nonce, ...box.cipherText, ...box.mac.bytes]);
  }

  Future<List<int>> auf(List<int> d) async {
    if (d.length < 4 + 12 + 16 || !List.generate(4, (i) => d[i] == _kopf[i]).every((x) => x)) throw SchluesselFalsch();
    final box = SecretBox(d.sublist(16, d.length - 16), nonce: d.sublist(4, 16), mac: Mac(d.sublist(d.length - 16)));
    try {
      return await _algo.decrypt(box, secretKey: _key);
    } on SecretBoxAuthenticationError {
      throw SchluesselFalsch();
    }
  }
}

class Zugang {
  const Zugang({required this.host, required this.benutzer, required this.passwort, required this.ordner, this.art = 'smb', int? port})
      : port = port ?? (art == 'ftp' ? 21 : 445);
  final String host, benutzer, passwort;

  /// Bei SMB der Name der Freigabe, bei FTP der Ordner ab der Wurzel.
  final String ordner;
  final String art; // 'smb' oder 'ftp'
  final int port;
  int get standardPort => art == 'ftp' ? 21 : 445;

  String get _wurzel => art == 'ftp' ? '/${ordner.split('/').where((t) => t.isNotEmpty).join('/')}/' : '';

  /// Arbeitsordner von Arrivo, bei SMB innerhalb der Freigabe.
  String get basis => '${_wurzel}arrivo';

  /// Hier legt man neue Versionen der App ab (z. B. \\NAS\arrivo\update).
  String get updateOrdner => '${_wurzel}update';
}

class Ergebnis {
  int geholt = 0, gesendet = 0, geloescht = 0;
  bool get nichts => geholt == 0 && gesendet == 0 && geloescht == 0;
  @override
  String toString() => nichts ? 'Alles aktuell' : [if (geholt > 0) '$geholt geholt', if (gesendet > 0) '$gesendet gesendet', if (geloescht > 0) '$geloescht gelöscht'].join(', ');
}

/// Gleicht die Klienten dieses Handys mit dem NAS ab. Auf dem NAS liegt alles
/// verschlüsselt:  `arrivo/k/ID~STAND.bin`  (Klient oder Löschvermerk)
///                 `arrivo/f/FOTO.bin`        (Foto)
/// Bei gleichzeitigen Änderungen gewinnt die neuere.
class Abgleicher {
  Abgleicher(this.store, this.zugang, this.krypto);
  final Store store;
  final Zugang zugang;
  final Krypto krypto;

  static int stand(Klient k) => k.geaendert.millisecondsSinceEpoch;

  /// Prüft Zugang und Schlüssel, ohne etwas zu verändern (außer Ordner anlegen).
  Future<void> pruefen([Ablage? offen]) async {
    final ftp = offen ?? await Ablage.oeffnen(zugang);
    try {
      await ftp.ordnerAnlegen('${zugang.basis}/k');
      await ftp.ordnerAnlegen('${zugang.basis}/f');
      final probe = '${zugang.basis}/schluessel.bin';
      final namen = await ftp.liste(zugang.basis);
      if (namen.contains('schluessel.bin')) {
        final t = utf8.decode(await krypto.auf(await ftp.holen(probe)));
        if (t != 'arrivo') throw SchluesselFalsch();
      } else {
        await ftp.ablegen(probe, await krypto.zu(utf8.encode('arrivo')));
      }
    } finally {
      if (offen == null) await ftp.trennen();
    }
  }

  Future<Ergebnis> abgleichen([Ablage? offen]) async {
    final e = Ergebnis();
    final ftp = offen ?? await Ablage.oeffnen(zugang);
    try {
      final kDir = '${zugang.basis}/k', fDir = '${zugang.basis}/f';
      await ftp.ordnerAnlegen(kDir);
      await ftp.ordnerAnlegen(fDir);

      // Was liegt auf dem NAS?
      final fern = <String, int>{}; // id → neuester Stand
      final dateien = <String, List<String>>{}; // id → alle Dateinamen
      for (final n in await ftp.liste(kDir)) {
        final m = RegExp(r'^(.+)~(\d+)\.bin$').firstMatch(n);
        if (m == null) continue;
        final id = m.group(1)!, st = int.parse(m.group(2)!);
        dateien.putIfAbsent(id, () => []).add(n);
        if (st > (fern[id] ?? -1)) fern[id] = st;
      }
      final fotosFern = (await ftp.liste(fDir)).where((n) => n.endsWith('.bin')).map((n) => n.substring(0, n.length - 4)).toSet();

      // 1. Neueres vom NAS holen
      for (final MapEntry(key: id, value: st) in fern.entries) {
        final lokal = store.finde(id);
        final hier = lokal != null ? stand(lokal) : (store.geloescht[id] ?? -1);
        if (st <= hier) continue;
        final j = jsonDecode(utf8.decode(await krypto.auf(await ftp.holen('$kDir/$id~$st.bin')))) as Map<String, dynamic>;
        if (j['geloescht'] == true) {
          if (lokal != null) e.geloescht++;
          await store.fernEntfernen(id, st);
          continue;
        }
        final k = Klient.fromJson(j);
        for (final f in k.fotos) {
          if (!store.fotoDa(f.datei) && fotosFern.contains(f.datei)) {
            await store.fotoSchreiben(f.datei, await krypto.auf(await ftp.holen('$fDir/${f.datei}.bin')));
          }
        }
        k.fotos.removeWhere((f) => !store.fotoDa(f.datei)); // fehlende Fotos nicht anzeigen
        await store.uebernehmen(k);
        e.geholt++;
      }

      // 2. Eigene Änderungen senden
      Future<void> senden(String id, int st, Map<String, dynamic> inhalt) async {
        await ftp.ablegen('$kDir/$id~$st.bin', await krypto.zu(utf8.encode(jsonEncode(inhalt))));
        for (final alt in dateien[id] ?? const <String>[]) {
          if (alt != '$id~$st.bin') await ftp.loeschen('$kDir/$alt');
        }
      }

      for (final k in [...store.klienten]) {
        final st = stand(k);
        if (st <= (fern[k.id] ?? -1)) continue;
        for (final f in k.fotos) {
          if (fotosFern.contains(f.datei) || !store.fotoDa(f.datei)) continue;
          await ftp.ablegen('$fDir/${f.datei}.bin', await krypto.zu(await store.fotoDatei(f).readAsBytes()));
          fotosFern.add(f.datei);
        }
        await senden(k.id, st, k.toJson());
        e.gesendet++;
      }
      for (final MapEntry(key: id, value: t) in {...store.geloescht}.entries) {
        final st = fern[id];
        if (st == null || t <= st) continue; // nie hochgeladen oder schon bekannt
        await senden(id, t, {'id': id, 'geloescht': true});
        e.gesendet++;
      }
      return e;
    } finally {
      if (offen == null) await ftp.trennen();
    }
  }
}
