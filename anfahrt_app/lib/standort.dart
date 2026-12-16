import 'dart:async';
import 'dart:math';

import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// Fragt bei Bedarf nach der Standort-Berechtigung.
/// Gibt eine Fehlermeldung zurück oder null, wenn alles passt.
Future<String?> standortErlauben() async {
  if (!await Geolocator.isLocationServiceEnabled()) {
    return 'Standort ist am Handy ausgeschaltet. Bitte in den Schnelleinstellungen einschalten.';
  }
  var p = await Geolocator.checkPermission();
  if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
  if (p == LocationPermission.denied) return 'Ohne Standort-Erlaubnis geht das leider nicht.';
  if (p == LocationPermission.deniedForever) {
    return 'Standort ist für die App gesperrt. Bitte in den Android-Einstellungen unter Apps › Arrivo › Berechtigungen erlauben.';
  }
  return null;
}

/// Aktuelle Position, möglichst genau. Wirft eine Exception mit lesbarer Meldung.
Future<({LatLng punkt, double genauigkeit})> hierStehe() async {
  final fehler = await standortErlauben();
  if (fehler != null) throw Exception(fehler);
  final p = await Geolocator.getCurrentPosition(
    locationSettings: AndroidSettings(accuracy: LocationAccuracy.best, timeLimit: const Duration(seconds: 20)),
  );
  return (punkt: LatLng(p.latitude, p.longitude), genauigkeit: p.accuracy);
}

Future<LatLng?> letzterStandort() async {
  try {
    final p = await Geolocator.getLastKnownPosition();
    return p == null ? null : LatLng(p.latitude, p.longitude);
  } catch (_) {
    return null;
  }
}

/// Laufende Positionen, auch wenn der Bildschirm aus ist oder die Kamera offen ist
/// (Android zeigt dazu eine Benachrichtigung).
///
/// Geolocator kennt nur einen Positions-Strom gleichzeitig. Darum laufen alle
/// Anfragen (Navigation, Wegaufzeichnung, Kilometerzähler) über [Ortung]: Sie
/// abonniert einmal mit der feinsten gewünschten Einstellung und verteilt.
Stream<Position> positionen({required String titel, required String text, int abstand = 2}) {
  late final _Anfrage a;
  final c = StreamController<Position>(
    onListen: () => Ortung._an(a),
    onCancel: () => Ortung._aus(a),
  );
  a = _Anfrage(titel, text, abstand, c);
  return c.stream;
}

class _Anfrage {
  _Anfrage(this.titel, this.text, this.abstand, this.ziel);
  final String titel, text;
  final int abstand;
  final StreamController<Position> ziel;
}

class Ortung {
  static final List<_Anfrage> _aktiv = [];
  static StreamSubscription<Position>? _sub;
  static (int, String, String)? _laeuftMit;

  static void _an(_Anfrage a) {
    _aktiv.add(a);
    _neuAbonnieren();
  }

  static void _aus(_Anfrage a) {
    _aktiv.remove(a);
    _neuAbonnieren();
  }

  static void _neuAbonnieren() {
    if (_aktiv.isEmpty) {
      _sub?.cancel();
      _sub = null;
      _laeuftMit = null;
      return;
    }
    final abstand = _aktiv.map((a) => a.abstand).reduce(min);
    final zuletzt = _aktiv.last; // die neueste Anfrage bestimmt den Text der Benachrichtigung
    final wunsch = (abstand, zuletzt.titel, zuletzt.text);
    if (wunsch == _laeuftMit && _sub != null) return;
    _sub?.cancel();
    _laeuftMit = wunsch;
    _sub = Geolocator.getPositionStream(
      locationSettings: AndroidSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: abstand,
        intervalDuration: Duration(seconds: abstand <= 2 ? 1 : 2),
        foregroundNotificationConfig: ForegroundNotificationConfig(
          notificationTitle: zuletzt.titel,
          notificationText: zuletzt.text,
          enableWakeLock: true,
          setOngoing: true,
        ),
      ),
    ).listen(
      (p) {
        for (final a in List.of(_aktiv)) {
          a.ziel.add(p);
        }
      },
      onError: (Object f) {
        for (final a in List.of(_aktiv)) {
          a.ziel.addError(f);
        }
      },
    );
  }
}
