import 'package:flutter/services.dart';

import 'ablage.dart';

/// Android-Funktionen von Arrivo: Version, VPN-Tunnel, Updates installieren.
class System {
  static const _k = MethodChannel('arrivo/system');

  static Future<T?> _ruf<T>(String m, [Map<String, Object?>? a]) async {
    try {
      return await _k.invokeMethod<T>(m, a);
    } on PlatformException catch (e) {
      throw AblageFehler(e.message ?? e.code, kennung: e.code);
    } on MissingPluginException {
      throw AblageFehler('Auf diesem Gerät nicht verfügbar');
    }
  }

  static Future<String> version() async => (await _ruf<String>('version')) ?? '0';
  static Future<bool> vpnErlaubt() async => (await _ruf<bool>('vpnErlaubt')) ?? false;
  static Future<bool> vpnErlauben() async => (await _ruf<bool>('vpnErlauben')) ?? false;
  static Future<void> vpnPruefen(String konfig, String host) => _ruf<bool>('vpnPruefen', {'konfig': konfig, 'host': host});
  static Future<void> vpnAn(String konfig, String host) => _ruf<bool>('vpnAn', {'konfig': konfig, 'host': host});
  static Future<void> vpnAus() async {
    try {
      await _ruf<bool>('vpnAus');
    } catch (_) {}
  }

  /// 'ok' oder 'erlaubnis' (Android muss erst erlauben, dass Arrivo Apps installiert).
  static Future<String> apkInstallieren(String pfad) async => (await _ruf<String>('apkInstallieren', {'pfad': pfad})) ?? 'ok';
}

/// Vergleicht Versionen wie „0.9.10“ und „0.9.2“ Zahl für Zahl.
int versionVergleichen(String a, String b) {
  List<int> z(String v) => v.split(RegExp(r'[.+]')).map((t) => int.tryParse(t) ?? 0).toList();
  final x = z(a), y = z(b);
  for (var i = 0; i < 3; i++) {
    final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
    if (d != 0) return d.sign;
  }
  return 0;
}

/// Version aus einem Dateinamen wie „Arrivo-0.9.2.apk“, sonst null.
String? versionAusDatei(String datei) => RegExp(r'^arrivo[-_ ]v?(\d+(?:\.\d+){1,2})(?:\+\d+)?\.apk$', caseSensitive: false).firstMatch(datei)?.group(1);
