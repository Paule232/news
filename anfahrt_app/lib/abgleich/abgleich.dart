import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:material_ui/material_ui.dart';

import '../model.dart';
import 'abgleicher.dart';
import 'ablage.dart';
import 'system.dart';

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

  /// WireGuard-Konfiguration der FRITZ!Box für unterwegs (nur dieses Handy).
  String? _vpn;
  bool get vpnEingerichtet => _vpn != null;
  bool zuletztUeberVpn = false;

  String eigeneVersion = '';
  String? updateVersion; // neuere Version auf dem NAS
  String? _updateDatei;
  bool updateLaedt = false;

  Timer? _bald, _regelmaessig;
  bool _nochmal = false;

  Future<void> laden() async {
    try {
      final z = await _s.read(key: 'ab_zugang');
      final k = await _s.read(key: 'ab_schluessel');
      an = await _s.read(key: 'ab_an') != '0';
      _vpn = await _s.read(key: 'ab_vpn');
      if (z != null && k != null) {
        zugang = _zugangAus(jsonDecode(z) as Map<String, dynamic>);
        _schluessel = base64Decode(k);
      }
    } catch (_) {
      zugang = null;
      _schluessel = null;
    }
    try {
      eigeneVersion = await System.version();
    } catch (_) {}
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
    await _s.delete(key: 'ab_vpn');
    zugang = null;
    _schluessel = null;
    _vpn = null;
    updateVersion = null;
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
      Future<Ergebnis> durchgang() => _mitVerbindung((a) async {
            final e = await Abgleicher(store, zugang!, Krypto(_schluessel!)).abgleichen(a);
            await _updateSuchen(a);
            return e;
          });
      Ergebnis e;
      try {
        e = await durchgang();
      } on AblageFehler catch (f) {
        // Das NAS wacht oft erst beim ersten Zugriff auf: einmal kurz warten und neu versuchen.
        if (f.kennung != 'zeit') rethrow;
        await Future.delayed(const Duration(seconds: 5));
        e = await durchgang();
      }
      zuletzt = DateTime.now();
      meldung = '$e${zuletztUeberVpn ? ' (über VPN)' : ''}';
      fehler = false;
    } on AblageFehler catch (f) {
      meldung = f.kennung == 'zeit' ? '${f.text} Vermutlich schlief die Festplatte – beim nächsten Mal klappt es meist.' : f.text;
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

  // ------------------------------------------------------------ Verbindung

  static Future<bool> _erreichbar(Zugang z, {Duration zeit = const Duration(milliseconds: 1500)}) async {
    try {
      final s = await Socket.connect(z.host, z.port, timeout: zeit);
      s.destroy();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Öffnet die Verbindung zum NAS: zu Hause direkt, unterwegs über den
  /// WireGuard-Tunnel (der nur für Arrivo gilt und danach wieder schließt).
  Future<T> _mitVerbindung<T>(Future<T> Function(Ablage a) arbeit) async {
    final z = zugang!;
    var tunnel = false;
    zuletztUeberVpn = false;
    if (!await _erreichbar(z) && _vpn != null) {
      if (!await System.vpnErlaubt()) {
        throw AblageFehler('Unterwegs-Zugang: Arrivo darf kein VPN öffnen. Unter Abgleich mit NAS erneut erlauben.', kennung: 'vpn_erlaubnis');
      }
      await System.vpnAn(_vpn!, z.host);
      tunnel = true;
      var da = false;
      for (var i = 0; i < 12 && !da; i++) {
        da = await _erreichbar(z, zeit: const Duration(seconds: 1));
        if (!da) await Future.delayed(const Duration(milliseconds: 500));
      }
      if (!da) {
        await System.vpnAus();
        throw AblageFehler('NAS auch über VPN nicht erreichbar. Ist die FRITZ!Box online?', kennung: 'nicht_erreichbar');
      }
      zuletztUeberVpn = true;
    }
    try {
      final a = await Ablage.oeffnen(z);
      try {
        return await arbeit(a);
      } finally {
        await a.trennen();
      }
    } finally {
      if (tunnel) await System.vpnAus();
    }
  }

  // ------------------------------------------------------------ Unterwegs (VPN)

  /// Konfiguration aus dem QR-Code der FRITZ!Box übernehmen.
  Future<void> vpnEinrichten(String konfig) async {
    await System.vpnPruefen(konfig, zugang!.host);
    if (!await System.vpnErlauben()) {
      throw AblageFehler('Ohne diese Erlaubnis kann Arrivo unterwegs nicht abgleichen.', kennung: 'vpn_erlaubnis');
    }
    await _s.write(key: 'ab_vpn', value: konfig);
    _vpn = konfig;
    notifyListeners();
  }

  Future<void> vpnErneutErlauben() async {
    await System.vpnErlauben();
    notifyListeners();
  }

  Future<void> vpnEntfernen() async {
    await _s.delete(key: 'ab_vpn');
    _vpn = null;
    notifyListeners();
  }

  /// Baut den Tunnel testweise auf, auch wenn das NAS direkt erreichbar ist.
  Future<bool> vpnTesten() async {
    if (_vpn == null) return false;
    try {
      await System.vpnAn(_vpn!, zugang!.host);
      for (var i = 0; i < 12; i++) {
        if (await _erreichbar(zugang!, zeit: const Duration(seconds: 1))) return true;
        await Future.delayed(const Duration(milliseconds: 500));
      }
      return false;
    } finally {
      await System.vpnAus();
    }
  }

  // ------------------------------------------------------------ Updates

  Future<void> _updateSuchen(Ablage a) async {
    if (eigeneVersion.isEmpty) return;
    String? beste, datei;
    for (final n in await a.liste(zugang!.updateOrdner)) {
      final v = versionAusDatei(n);
      if (v == null) continue;
      if (versionVergleichen(v, eigeneVersion) > 0 && (beste == null || versionVergleichen(v, beste) > 0)) {
        beste = v;
        datei = n;
      }
    }
    updateVersion = beste;
    _updateDatei = datei;
  }

  /// Lädt das Update vom NAS und übergibt es an Android zur Installation.
  /// Gibt 'erlaubnis' zurück, wenn Android das Installieren erst erlauben muss.
  Future<String> updateInstallieren() async {
    if (_updateDatei == null) return 'ok';
    updateLaedt = true;
    notifyListeners();
    try {
      final daten = await _mitVerbindung((a) => a.holen('${zugang!.updateOrdner}/$_updateDatei'));
      final dir = Directory('${(await getTemporaryDirectory()).path}/updates');
      if (await dir.exists()) await dir.delete(recursive: true);
      await dir.create(recursive: true);
      final f = File('${dir.path}/Arrivo-$updateVersion.apk');
      await f.writeAsBytes(daten, flush: true);
      return await System.apkInstallieren(f.path);
    } finally {
      updateLaedt = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _bald?.cancel();
    _regelmaessig?.cancel();
    super.dispose();
  }
}
