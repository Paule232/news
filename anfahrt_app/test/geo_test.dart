import 'package:anfahrt/geo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  test('Koordinaten aus Text und Links', () {
    expect(koordAusText('51.31842, 9.47120'), const LatLng(51.31842, 9.4712));
    expect(koordAusText('https://www.google.com/maps/place/X/@51.1,9.2,17z/data=!3d51.2!4d9.3'), const LatLng(51.2, 9.3));
    expect(koordAusText('https://maps.google.com/?q=48.1,11.5'), const LatLng(48.1, 11.5));
    expect(koordAusText('Hauptstraße 5'), isNull);
  });

  test('Strecken-Text', () {
    expect(strecke(57), '60 m');
    expect(strecke(1240), '1,2 km');
    expect(streckeGesprochen(320), 'In 300 Metern');
  });

  test('Position auf der Route', () {
    final pts = [const LatLng(51.0, 9.0), const LatLng(51.0, 9.01), const LatLng(51.01, 9.01)];
    final r = Fahrweg(pts, [
      Schritt(punkt: pts[0], index: 0, typ: 'depart', richtung: '', strasse: ''),
      Schritt(punkt: pts[1], index: 1, typ: 'turn', richtung: 'left', strasse: 'Lindenweg'),
      Schritt(punkt: pts[2], index: 2, typ: 'arrive', richtung: '', strasse: ''),
    ], 1800, 200, Modus.auto);
    final a = aufRoute(r, const LatLng(51.0001, 9.005), 0);
    expect(a.index, 0);
    expect(a.abstand, lessThan(15));
    expect(a.entlang, closeTo(r.kum[1] / 2, 10));
    expect(r.schritte[1].text(Modus.auto), 'Links abbiegen');
  });

  test('Aufgezeichneter Weg wird zur Fußroute', () {
    final pfad = [const LatLng(51.0, 9.0), const LatLng(51.0003, 9.0), const LatLng(51.0003, 9.0004)];
    final r = ausPfad(pfad);
    expect(r.aufgezeichnet, isTrue);
    expect(r.laenge, closeTo(33.4 + 28, 3));
    final a = aufRoute(r, const LatLng(51.0003, 9.0002), 0);
    expect(a.entlang, closeTo(33.4 + 14, 3));
  });

  test('Adresse aufräumen und zerlegen', () {
    expect(adresseAufraeumen('Hauptstr. 5a, 2. OG, 12345 Musterstadt'), 'Hauptstraße 5a, 12345 Musterstadt');
    expect(adresseAufraeumen('Bahnhof Str. 3 (Hinterhaus), 01234 Bad Neustadt, Deutschland'), 'Bahnhof Straße 3, 01234 Bad Neustadt');
    expect(adresseAufraeumen('c/o Meier, Lindenweg 3\nWaldhausen'), 'Lindenweg 3, Waldhausen');
    final a = adresseZerlegen('Kirchgasse 1 b, 12346 Waldhausen')!;
    expect((a.strasse, a.nr, a.plz, a.ort), ('Kirchgasse', '1b', '12346', 'Waldhausen'));
    final b = adresseZerlegen('Am Bach 12-14, Waldhausen')!;
    expect((b.strasse, b.nr, b.plz, b.ort), ('Am Bach', '12-14', null, 'Waldhausen'));
    final c = adresseZerlegen('12345 Musterstadt, Hauptstr. 5')!;
    expect((c.strasse, c.nr, c.plz, c.ort), ('Hauptstraße', '5', '12345', 'Musterstadt'));
    expect(adresseZerlegen('Musterstadt'), isNull);
  });
}
