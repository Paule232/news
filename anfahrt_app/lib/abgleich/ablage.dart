import 'package:flutter/services.dart';

import 'abgleicher.dart';
import 'ftp.dart';

/// Fehler beim Zugriff auf das NAS. [kennung]: anmeldung, nicht_erreichbar,
/// freigabe, rechte oder fehler.
class AblageFehler implements Exception {
  AblageFehler(this.text, {this.kennung = 'fehler'});
  final String text;
  final String kennung;
  @override
  String toString() => text;
}

/// Ein Ordner auf dem NAS, egal ob per SMB oder FTP erreicht.
abstract class Ablage {
  Future<void> ordnerAnlegen(String pfad);
  Future<List<String>> liste(String pfad);
  Future<Uint8List> holen(String pfad);
  Future<void> ablegen(String pfad, List<int> daten);
  Future<void> loeschen(String pfad);
  Future<void> trennen();

  static Future<Ablage> oeffnen(Zugang z) => z.art == 'ftp'
      ? Ftp.verbinden(z.host, z.benutzer, z.passwort, port: z.port)
      : SmbAblage.oeffnen(z);
}

/// SMB über den Android-Teil der App (Bibliothek smbj).
class SmbAblage implements Ablage {
  SmbAblage._(this._id);
  final int _id;
  static const _k = MethodChannel('arrivo/smb');

  static Future<T?> _ruf<T>(String m, Map<String, Object?> a) async {
    try {
      return await _k.invokeMethod<T>(m, a);
    } on PlatformException catch (e) {
      throw AblageFehler(e.message ?? e.code, kennung: e.code);
    } on MissingPluginException {
      throw AblageFehler('SMB wird auf diesem Gerät nicht unterstützt');
    }
  }

  static Future<SmbAblage> oeffnen(Zugang z) async {
    final id = await _ruf<int>('oeffnen', {'host': z.host, 'port': z.port, 'benutzer': z.benutzer, 'passwort': z.passwort, 'freigabe': z.ordner});
    return SmbAblage._(id!);
  }

  @override
  Future<void> ordnerAnlegen(String pfad) => _ruf<void>('ordnerAnlegen', {'id': _id, 'pfad': pfad});
  @override
  Future<List<String>> liste(String pfad) async => [...?(await _ruf<List<Object?>>('liste', {'id': _id, 'pfad': pfad}))?.cast<String>()];
  @override
  Future<Uint8List> holen(String pfad) async => (await _ruf<Uint8List>('holen', {'id': _id, 'pfad': pfad}))!;
  @override
  Future<void> ablegen(String pfad, List<int> daten) => _ruf<void>('ablegen', {'id': _id, 'pfad': pfad, 'daten': Uint8List.fromList(daten)});
  @override
  Future<void> loeschen(String pfad) => _ruf<void>('loeschen', {'id': _id, 'pfad': pfad});
  @override
  Future<void> trennen() async {
    try {
      await _ruf<void>('schliessen', {'id': _id});
    } catch (_) {}
  }
}
