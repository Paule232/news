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
    return 'Standort ist für die App gesperrt. Bitte in den Android-Einstellungen unter Apps › Anfahrtskarte › Berechtigungen erlauben.';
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
Stream<Position> positionen({required String titel, required String text, int abstand = 2}) => Geolocator.getPositionStream(
      locationSettings: AndroidSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: abstand,
        intervalDuration: const Duration(seconds: 1),
        foregroundNotificationConfig: ForegroundNotificationConfig(
          notificationTitle: titel,
          notificationText: text,
          enableWakeLock: true,
          setOngoing: true,
        ),
      ),
    );
