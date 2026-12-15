import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

class FtpFehler implements Exception {
  FtpFehler(this.text, {this.anmeldung = false});
  final String text;
  final bool anmeldung; // Benutzer oder Passwort falsch
  @override
  String toString() => text;
}

/// Kleiner FTP-Client (passiver Modus, Binärübertragung). Reicht für das
/// Ablegen und Holen der verschlüsselten Arrivo-Pakete auf dem NAS.
class Ftp {
  Ftp._(this._host, this._s, this._zeilen);
  final String _host;
  final Socket _s;
  final StreamIterator<String> _zeilen;

  static const _zeit = Duration(seconds: 15);

  static Future<Ftp> verbinden(String host, String benutzer, String passwort, {int port = 21, Duration zeit = const Duration(seconds: 4)}) async {
    final Socket s;
    try {
      s = await Socket.connect(host, port, timeout: zeit);
    } on SocketException {
      throw FtpFehler('NAS nicht erreichbar');
    }
    final f = Ftp._(host, s, StreamIterator(utf8.decoder.bind(s).transform(const LineSplitter())));
    try {
      await f._antwort([220]);
      final u = await f._befehl('USER $benutzer', [230, 331]);
      if (u.$1 == 331) {
        final p = await f._befehl('PASS $passwort', [230, 530]);
        if (p.$1 == 530) throw FtpFehler('Benutzer oder Passwort falsch', anmeldung: true);
      }
      await f._befehl('TYPE I', [200]);
      return f;
    } catch (_) {
      await f.trennen();
      rethrow;
    }
  }

  Future<(int, String)> _antwort(List<int> ok) async {
    if (!await _zeilen.moveNext().timeout(_zeit)) throw FtpFehler('Verbindung abgebrochen');
    var z = _zeilen.current;
    final code = int.tryParse(z.length >= 3 ? z.substring(0, 3) : '') ?? 0;
    final text = StringBuffer(z);
    if (z.length > 3 && z[3] == '-') {
      // mehrzeilige Antwort bis "123 "
      do {
        if (!await _zeilen.moveNext().timeout(_zeit)) throw FtpFehler('Verbindung abgebrochen');
        z = _zeilen.current;
        text.writeln(z);
      } while (!z.startsWith('$code '));
    }
    if (!ok.contains(code)) throw FtpFehler('NAS meldet: $text');
    return (code, text.toString());
  }

  Future<(int, String)> _befehl(String b, List<int> ok) {
    _s.write('$b\r\n');
    return _antwort(ok);
  }

  /// Datenverbindung im passiven Modus. Die Adresse aus der Antwort wird
  /// ignoriert und stattdessen die des NAS genommen (sicherer bei NAT).
  Future<Socket> _daten() async {
    final (_, t) = await _befehl('PASV', [227]);
    final m = RegExp(r'(\d+),(\d+),(\d+),(\d+),(\d+),(\d+)').firstMatch(t);
    if (m == null) throw FtpFehler('Unerwartete Antwort auf PASV');
    final port = int.parse(m.group(5)!) * 256 + int.parse(m.group(6)!);
    return Socket.connect(_host, port, timeout: _zeit);
  }

  Future<void> ordnerAnlegen(String pfad) async {
    final teile = pfad.split('/').where((t) => t.isNotEmpty).toList();
    for (var i = 1; i <= teile.length; i++) {
      final p = '/${teile.sublist(0, i).join('/')}';
      try {
        await _befehl('MKD $p', [257]);
      } on FtpFehler {
        // gibt es schon (oder ist eine Freigabe) – prüfen, ob man hinein kann
        await _befehl('CWD $p', [250]);
      }
    }
    await _befehl('CWD /', [250]);
  }

  /// Dateinamen in einem Ordner (ohne Pfad).
  Future<List<String>> liste(String pfad) async {
    final d = await _daten();
    try {
      await _befehl('NLST $pfad', [125, 150]);
    } on FtpFehler {
      d.destroy();
      return []; // leerer Ordner: manche Server melden dann einen Fehler
    }
    final roh = await utf8.decoder.bind(d).join().timeout(const Duration(minutes: 1));
    await _antwort([226, 250]);
    return roh
        .split(RegExp(r'\r?\n'))
        .map((z) => z.trim())
        .where((z) => z.isNotEmpty)
        .map((z) => z.substring(z.lastIndexOf('/') + 1))
        .where((z) => z != '.' && z != '..')
        .toList();
  }

  Future<Uint8List> holen(String pfad) async {
    final d = await _daten();
    try {
      await _befehl('RETR $pfad', [125, 150]);
    } catch (_) {
      d.destroy();
      rethrow;
    }
    final b = BytesBuilder(copy: false);
    await d.forEach(b.add).timeout(const Duration(minutes: 5));
    await _antwort([226, 250]);
    return b.takeBytes();
  }

  /// Legt die Datei erst unter einem Zwischennamen ab und benennt sie dann um,
  /// damit andere Handys nie eine halbe Datei lesen.
  Future<void> ablegen(String pfad, List<int> daten) async {
    final tmp = '$pfad.tmp';
    final d = await _daten();
    try {
      await _befehl('STOR $tmp', [125, 150]);
    } catch (_) {
      d.destroy();
      rethrow;
    }
    d.add(daten);
    await d.flush();
    await d.close();
    await _antwort([226, 250]);
    await _befehl('RNFR $tmp', [350]);
    await _befehl('RNTO $pfad', [250]);
  }

  Future<void> loeschen(String pfad) async {
    try {
      await _befehl('DELE $pfad', [250]);
    } on FtpFehler {
      // schon weg
    }
  }

  Future<void> trennen() async {
    try {
      _s.write('QUIT\r\n');
      await _s.flush();
    } catch (_) {}
    _s.destroy();
  }
}
