import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

import '../model.dart';
import 'abgleicher.dart';
import 'ablage.dart';

/// Automatischer Abgleich mit dem NAS. Läuft nur, wenn das NAS erreichbar ist;
/// sonst arbeitet die App einfach weiter und versucht es später noch einmal.
class Abgleich extends ChangeNotifier {
  Abgleich(this.store);
  final Store store;
  static const _s = FlutterSecureStorage();

  Zugang? zugang;
  List<int>? _schluessel;
  bool an = true;

  bool laeuft = false;
  DateTime? zuletzt; // letzter erfolgreicher Abgleich
  String meldung = '';
  bool fehler = false;

  bool get eingerichtet => zugang != null && _schluessel != null;

  Timer? _bald, _regelmaessig;
  bool _nochmal = false;

  Future<void> laden() async {
    try {
      final z = await _s.read(key: 'ab_zugang');
      final k = await _s.read(key: 'ab_schluessel');
      an = await _s.read(key: 'ab_an') != '0';
      if (z != null && k != null) {
        zugang = _zugangAus(jsonDecode(z) as Map<String, dynamic>);
        _schluessel = base64Decode(k);
      }
    } catch (_) {
      zugang = null;
      _schluessel = null;
    }
    _regelmaessig = Timer.periodic(const Duration(minutes: 5), (_) => bald(sofort: true));
    notifyListeners();
  }

  static Zugang _zugangAus(Map<String, dynamic> j) => Zugang(
        host: j['h'] as String,
        benutzer: j['u'] as String,
        passwort: j['p'] as String,
        ordner: j['d'] as String,
        art: (j['art'] ?? 'smb') as String,
        port: j['port'] as int?,
      );

  static Map<String, dynamic> _zugangJson(Zugang z) => {'h': z.host, 'u': z.benutzer, 'p': z.passwort, 'd': z.ordner, 'art': z.art, if (z.port != z.standardPort) 'port': z.port};

  /// Inhalt des QR-Codes für ein weiteres Handy (Zugang + Teamschlüssel).
  String qrInhalt() => jsonEncode({'arrivo': 1, ..._zugangJson(zugang!), 'k': base64Encode(_schluessel!)});

  /// Liest einen QR-Code eines anderen Handys. null, wenn es kein Arrivo-Code ist.
  static (Zugang, List<int>)? qrLesen(String text) {
    try {
      final j = jsonDecode(text) as Map<String, dynamic>;
      if (j['arrivo'] != 1) return null;
      final k = base64Decode(j['k'] as String);
      if (k.length != 32) return null;
      return (_zugangAus(j), k);
    } catch (_) {
      return null;
    }
  }

  static List<int> neuerSchluessel() => Krypto.neuerSchluessel();

  /// Zugang testen und speichern. Wirft eine Ausnahme mit lesbarem Text.
  Future<void> einrichten(Zugang z, List<int> schluessel) async {
    await Abgleicher(store, z, Krypto(schluessel)).pruefen();
    await _s.write(key: 'ab_zugang', value: jsonEncode(_zugangJson(z)));
    await _s.write(key: 'ab_schluessel', value: base64Encode(schluessel));
    zugang = z;
    _schluessel = schluessel;
    an = true;
    await _s.write(key: 'ab_an', value: '1');
    meldung = '';
    fehler = false;
    notifyListeners();
    await jetzt();
  }

  Future<void> anSchalten(bool v) async {
    an = v;
    await _s.write(key: 'ab_an', value: v ? '1' : '0');
    notifyListeners();
    if (v) bald(sofort: true);
  }

  /// Abgleich auf diesem Handy entfernen (die Daten bleiben).
  Future<void> entfernen() async {
    await _s.delete(key: 'ab_zugang');
    await _s.delete(key: 'ab_schluessel');
    zugang = null;
    _schluessel = null;
    zuletzt = null;
    meldung = '';
    fehler = false;
    notifyListeners();
  }

  /// Kurz nach einer Änderung abgleichen (mehrere Änderungen werden gebündelt).
  void bald({bool sofort = false}) {
    if (!eingerichtet || !an) return;
    _bald?.cancel();
    _bald = Timer(sofort ? Duration.zero : const Duration(seconds: 3), jetzt);
  }

  Future<void> jetzt() async {
    if (!eingerichtet) return;
    if (laeuft) {
      _nochmal = true;
      return;
    }
    laeuft = true;
    notifyListeners();
    try {
      final e = await Abgleicher(store, zugang!, Krypto(_schluessel!)).abgleichen();
      zuletzt = DateTime.now();
      meldung = e.toString();
      fehler = false;
    } on AblageFehler catch (f) {
      meldung = f.text;
      fehler = true;
    } on SchluesselFalsch catch (f) {
      meldung = f.toString();
      fehler = true;
    } catch (f) {
      meldung = 'Abgleich fehlgeschlagen: $f';
      fehler = true;
    } finally {
      laeuft = false;
      notifyListeners();
    }
    if (_nochmal) {
      _nochmal = false;
      bald();
    }
  }

  @override
  void dispose() {
    _bald?.cancel();
    _regelmaessig?.cancel();
    super.dispose();
  }
}
