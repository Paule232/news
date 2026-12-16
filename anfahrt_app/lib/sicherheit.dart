import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

/// Name, PIN und Fingerabdruck-Einstellung. Liegt im geschützten
/// Schlüsselspeicher von Android; die PIN nur als gesalzener Hash.
class Sicherheit {
  Sicherheit._();

  static const _s = FlutterSecureStorage();
  static final _auth = LocalAuthentication();

  static String name = '';

  /// Neue PINs haben 4 Stellen. Eine 6-stellige PIN aus Version 0.5
  /// gilt weiter, bis sie geändert wird.
  static const neuePinLaenge = 4;
  static int pinLaenge = neuePinLaenge;
  static bool biometrie = false;
  static bool _eingerichtet = false;
  static bool get eingerichtet => _eingerichtet;

  /// Nach so langer Zeit im Hintergrund wird die App wieder gesperrt.
  static const sperrNach = Duration(minutes: 5);

  /// Offene Navigationen: solange eine läuft, sperrt sich die App nicht.
  static int navigationen = 0;

  static Future<void> laden() async {
    try {
      name = await _s.read(key: 'name') ?? '';
      biometrie = await _s.read(key: 'biometrie') == '1';
      final hatPin = await _s.read(key: 'pin_hash') != null;
      pinLaenge = int.tryParse(await _s.read(key: 'pin_laenge') ?? '') ?? (hatPin ? 6 : neuePinLaenge);
      _eingerichtet = name.isNotEmpty && (await _s.read(key: 'pin_hash')) != null;
    } catch (_) {
      // Schlüsselspeicher defekt (z. B. nach Wiederherstellung): neu einrichten
      await _s.deleteAll();
      name = '';
      biometrie = false;
      _eingerichtet = false;
    }
  }

  static String _hash(String salz, String pin) {
    List<int> h = utf8.encode('$salz:$pin');
    for (var i = 0; i < 20000; i++) {
      h = sha256.convert(h).bytes;
    }
    return base64Encode(h);
  }

  static Future<void> einrichten({required String neuerName, required String pin, required bool mitBiometrie}) async {
    await nameSetzen(neuerName);
    await pinSetzen(pin);
    await biometrieSetzen(mitBiometrie);
    _eingerichtet = true;
  }

  static Future<void> nameSetzen(String n) async {
    name = n.trim();
    await _s.write(key: 'name', value: name);
  }

  static Future<void> pinSetzen(String pin) async {
    final r = Random.secure();
    final salz = base64Encode(List.generate(16, (_) => r.nextInt(256)));
    await _s.write(key: 'pin_salz', value: salz);
    await _s.write(key: 'pin_hash', value: _hash(salz, pin));
    await _s.write(key: 'pin_laenge', value: '${pin.length}');
    pinLaenge = pin.length;
    await _s.write(key: 'fehler', value: '0');
  }

  static Future<void> biometrieSetzen(bool an) async {
    biometrie = an;
    await _s.write(key: 'biometrie', value: an ? '1' : '0');
  }

  /// Wie lange noch gesperrt nach zu vielen Fehlversuchen.
  static Future<Duration> wartezeit() async {
    final bis = int.tryParse(await _s.read(key: 'gesperrt_bis') ?? '') ?? 0;
    final rest = bis - DateTime.now().millisecondsSinceEpoch;
    return rest > 0 ? Duration(milliseconds: rest) : Duration.zero;
  }

  /// Prüft die PIN. Ab 5 Fehlversuchen wird kurz gesperrt, jedes weitere Mal länger.
  static Future<bool> pinPruefen(String pin) async {
    final salz = await _s.read(key: 'pin_salz');
    final soll = await _s.read(key: 'pin_hash');
    if (salz == null || soll == null) return false;
    if (_hash(salz, pin) == soll) {
      await _s.write(key: 'fehler', value: '0');
      return true;
    }
    final fehler = (int.tryParse(await _s.read(key: 'fehler') ?? '') ?? 0) + 1;
    await _s.write(key: 'fehler', value: '$fehler');
    if (fehler >= 5) {
      final sek = 30 * (1 << (fehler - 5).clamp(0, 6)); // 30 s, 60 s, 2 min … bis 32 min
      await _s.write(key: 'gesperrt_bis', value: '${DateTime.now().millisecondsSinceEpoch + sek * 1000}');
    }
    return false;
  }

  /// Hat das Handy einen Fingerabdruck (oder Gesicht) eingerichtet?
  static Future<bool> biometrieVerfuegbar() async {
    try {
      return await _auth.isDeviceSupported() && (await _auth.getAvailableBiometrics()).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> biometriePruefen(String grund) async {
    try {
      return await _auth.authenticate(localizedReason: grund, biometricOnly: true);
    } catch (_) {
      return false;
    }
  }

  static Future<void> allesLoeschen() async {
    await _s.deleteAll();
    name = '';
    biometrie = false;
    pinLaenge = neuePinLaenge;
    _eingerichtet = false;
  }
}
