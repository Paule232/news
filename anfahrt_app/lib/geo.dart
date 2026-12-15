import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

const userAgent = 'Anfahrtskarte/0.1 (private Test-App)';
const _dist = Distance();

double meter(LatLng a, LatLng b) => _dist.as(LengthUnit.Meter, a, b);

String koord(LatLng p) => '${p.latitude.toStringAsFixed(5)}, ${p.longitude.toStringAsFixed(5)}';

/// "60 m", "850 m", "1,2 km", "14 km"
String strecke(double m) {
  if (m < 1000) {
    final r = m < 100 ? (m / 10).round() * 10 : (m / 50).round() * 50;
    return '${math.max(10, r)} m';
  }
  final km = m / 1000;
  return km < 10 ? '${km.toStringAsFixed(1).replaceAll('.', ',')} km' : '${km.round()} km';
}

/// Gesprochene Entfernung: "In 300 Metern", "In 1,5 Kilometern"
String streckeGesprochen(double m) {
  if (m < 1000) {
    final r = m < 100 ? (m / 10).round() * 10 : (m / 50).round() * 50;
    return 'In ${math.max(10, r)} Metern';
  }
  return 'In ${(m / 1000).toStringAsFixed(1).replaceAll('.', ',')} Kilometern';
}

String dauer(double s) {
  final min = (s / 60).round();
  if (min < 60) return '${math.max(1, min)} min';
  return '${min ~/ 60} h ${min % 60} min';
}

/// Liest Koordinaten aus Text: "51.318, 9.471", Google-Maps-Links mit @lat,lng
/// oder !3d…!4d…, sowie ?q=lat,lng.
LatLng? koordAusText(String s) {
  s = s.trim();
  final muster = [
    RegExp(r'!3d(-?\d+\.\d+)!4d(-?\d+\.\d+)'),
    RegExp(r'@(-?\d+\.\d+),\s*(-?\d+\.\d+)'),
    RegExp(r'[?&](?:q|query|destination|ll|daddr)=(-?\d+\.\d+)(?:,|%2C)\s*(-?\d+\.\d+)', caseSensitive: false),
    RegExp(r'^(-?\d{1,2}\.\d+)\s*[,;\s]\s*(-?\d{1,3}\.\d+)$'),
  ];
  for (final m in muster) {
    final r = m.firstMatch(s);
    if (r != null) {
      final lat = double.parse(r.group(1)!), lng = double.parse(r.group(2)!);
      if (lat.abs() <= 90 && lng.abs() <= 180) return LatLng(lat, lng);
    }
  }
  return null;
}

// ---------------------------------------------------------------------------
// Google-Maps-Links (öffnen die Google-Maps-App)

Uri gmFahren(LatLng p) => Uri.parse('https://www.google.com/maps/dir/?api=1&destination=${p.latitude},${p.longitude}&travelmode=driving');
Uri gmAdresse(String a) => Uri.parse('https://www.google.com/maps/dir/?api=1&destination=${Uri.encodeComponent(a)}&travelmode=driving');
Uri gmSatellit(LatLng p) => Uri.parse('https://www.google.com/maps/@?api=1&map_action=map&center=${p.latitude},${p.longitude}&zoom=20&basemap=satellite');
Uri gmStreetView(LatLng p) => Uri.parse('https://www.google.com/maps/@?api=1&map_action=pano&viewpoint=${p.latitude},${p.longitude}');

// ---------------------------------------------------------------------------
// Adresssuche (OpenStreetMap Nominatim)

class Treffer {
  Treffer(this.name, this.punkt);
  final String name;
  final LatLng punkt;
}

Future<List<Treffer>> adresseSuchen(String q) async {
  final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
    'q': q,
    'format': 'jsonv2',
    'limit': '6',
    'accept-language': 'de',
    'countrycodes': 'de,at,ch',
  });
  final r = await http.get(uri, headers: {'User-Agent': userAgent}).timeout(const Duration(seconds: 15));
  if (r.statusCode != 200) throw Exception('Suche nicht möglich (${r.statusCode})');
  final l = jsonDecode(r.body) as List;
  return l
      .map((e) => Treffer(e['display_name'] as String, LatLng(double.parse(e['lat'] as String), double.parse(e['lon'] as String))))
      .toList();
}

// ---------------------------------------------------------------------------
// Routing (OSRM-Server der FOSSGIS, OpenStreetMap-Daten)

enum Modus { auto, fuss }

class Schritt {
  Schritt({required this.punkt, required this.index, required this.typ, required this.richtung, required this.strasse, this.ausfahrt});
  final LatLng punkt; // Ort des Manövers
  int index; // Index in Fahrweg.punkte, am nächsten zum Manöver
  final String typ; // OSRM maneuver.type
  final String richtung; // OSRM maneuver.modifier
  final String strasse;
  final int? ausfahrt;

  bool get istZiel => typ == 'arrive';

  String text(Modus m) {
    final r = _richtungText(richtung, m);
    switch (typ) {
      case 'arrive':
        return 'Ziel erreicht';
      case 'roundabout':
      case 'rotary':
        return ausfahrt != null ? 'Im Kreisverkehr die $ausfahrt. Ausfahrt nehmen' : 'In den Kreisverkehr fahren';
      case 'exit roundabout':
      case 'exit rotary':
        return 'Kreisverkehr verlassen';
      case 'on ramp':
        return 'Auffahrt ${_seite(richtung)}nehmen';
      case 'off ramp':
        return 'Ausfahrt ${_seite(richtung)}nehmen';
      case 'fork':
        return 'An der Gabelung ${_halten(richtung)}';
      case 'end of road':
        return 'Am Ende der Straße $r';
      case 'merge':
        return 'Einfädeln';
      case 'depart':
        return m == Modus.fuss ? 'Losgehen' : 'Losfahren';
      default:
        return r[0].toUpperCase() + r.substring(1);
    }
  }

  IconData get icon {
    switch (typ) {
      case 'arrive':
        return Icons.flag;
      case 'roundabout':
      case 'rotary':
      case 'exit roundabout':
      case 'exit rotary':
        return Icons.roundabout_right;
      case 'merge':
        return Icons.merge;
      case 'fork':
        return richtung.contains('left') ? Icons.fork_left : Icons.fork_right;
      case 'on ramp':
      case 'off ramp':
        return richtung.contains('left') ? Icons.ramp_left : Icons.ramp_right;
    }
    switch (richtung) {
      case 'right':
        return Icons.turn_right;
      case 'left':
        return Icons.turn_left;
      case 'slight right':
        return Icons.turn_slight_right;
      case 'slight left':
        return Icons.turn_slight_left;
      case 'sharp right':
        return Icons.turn_sharp_right;
      case 'sharp left':
        return Icons.turn_sharp_left;
      case 'uturn':
        return Icons.u_turn_left;
      default:
        return Icons.straight;
    }
  }

  static String _seite(String r) => r.contains('left') ? 'links ' : r.contains('right') ? 'rechts ' : '';
  static String _halten(String r) => r.contains('left') ? 'links halten' : r.contains('right') ? 'rechts halten' : 'geradeaus';

  static String _richtungText(String r, Modus m) {
    final weiter = m == Modus.fuss ? 'geradeaus weitergehen' : 'geradeaus weiterfahren';
    switch (r) {
      case 'right':
        return 'rechts abbiegen';
      case 'left':
        return 'links abbiegen';
      case 'slight right':
        return 'leicht rechts halten';
      case 'slight left':
        return 'leicht links halten';
      case 'sharp right':
        return 'scharf rechts abbiegen';
      case 'sharp left':
        return 'scharf links abbiegen';
      case 'uturn':
        return m == Modus.fuss ? 'umkehren' : 'wenden';
      default:
        return weiter;
    }
  }
}

class Fahrweg {
  Fahrweg(this.punkte, this.schritte, this.laenge, this.sekunden, this.modus, {this.aufgezeichnet = false});
  final List<LatLng> punkte;
  final List<Schritt> schritte;
  final double laenge, sekunden;
  final Modus modus;
  final bool aufgezeichnet; // selbst gegangener Weg statt berechneter Route

  /// Kumulierte Strecke bis zu jedem Punkt, für "noch x m".
  late final List<double> kum = () {
    final k = <double>[0];
    for (var i = 1; i < punkte.length; i++) {
      k.add(k.last + meter(punkte[i - 1], punkte[i]));
    }
    return k;
  }();

}

Future<Fahrweg> routeHolen(LatLng von, LatLng nach, Modus m) async {
  final profil = m == Modus.auto ? 'routed-car/route/v1/driving' : 'routed-foot/route/v1/foot';
  final uri = Uri.parse('https://routing.openstreetmap.de/$profil/'
      '${von.longitude},${von.latitude};${nach.longitude},${nach.latitude}'
      '?overview=full&geometries=geojson&steps=true');
  final r = await http.get(uri, headers: {'User-Agent': userAgent}).timeout(const Duration(seconds: 20));
  if (r.statusCode != 200) throw Exception('Routenserver antwortet nicht (${r.statusCode})');
  final j = jsonDecode(r.body) as Map<String, dynamic>;
  if (j['code'] != 'Ok' || (j['routes'] as List).isEmpty) throw Exception('Keine Route gefunden');
  final rt = (j['routes'] as List).first as Map<String, dynamic>;
  final pts = ((rt['geometry'] as Map)['coordinates'] as List)
      .map((c) => LatLng(((c as List)[1] as num).toDouble(), (c[0] as num).toDouble()))
      .toList();
  final schritte = <Schritt>[];
  var ab = 0;
  for (final leg in rt['legs'] as List) {
    for (final s in (leg as Map)['steps'] as List) {
      final man = (s as Map)['maneuver'] as Map;
      final loc = man['location'] as List;
      final p = LatLng((loc[1] as num).toDouble(), (loc[0] as num).toDouble());
      // nächsten Routenpunkt ab dem letzten Schritt suchen
      var best = ab;
      var bd = double.infinity;
      for (var i = ab; i < pts.length; i++) {
        final d = meter(pts[i], p);
        if (d < bd) {
          bd = d;
          best = i;
        }
        if (d < 1) break;
      }
      ab = best;
      schritte.add(Schritt(
        punkt: p,
        index: best,
        typ: (man['type'] ?? '') as String,
        richtung: (man['modifier'] ?? '') as String,
        strasse: ((s['name'] ?? '') as String).trim(),
        ausfahrt: man['exit'] as int?,
      ));
    }
  }
  return Fahrweg(pts, schritte, (rt['distance'] as num).toDouble(), (rt['duration'] as num).toDouble(), m);
}

/// Wo auf der Fahrweg steht man? Liefert Index des nächsten Segments und Abstand zur Linie.
({int index, double abstand, double entlang}) aufRoute(Fahrweg r, LatLng p, int abIndex) {
  var bestI = abIndex;
  var bestD = double.infinity;
  var bestT = 0.0;
  final ende = math.min(r.punkte.length - 1, abIndex + 400);
  final start = math.max(0, abIndex - 5);
  for (var i = start; i < ende; i++) {
    final (d, t) = _abstandSegment(p, r.punkte[i], r.punkte[i + 1]);
    if (d < bestD) {
      bestD = d;
      bestI = i;
      bestT = t;
    }
  }
  if (r.punkte.length < 2) return (index: 0, abstand: meter(p, r.punkte.first), entlang: 0);
  final seg = r.kum[bestI + 1] - r.kum[bestI];
  return (index: bestI, abstand: bestD, entlang: r.kum[bestI] + seg * bestT);
}

(double, double) _abstandSegment(LatLng p, LatLng a, LatLng b) {
  // lokal flach rechnen (für kurze Strecken genau genug)
  final k = math.cos(p.latitude * math.pi / 180);
  final ax = a.longitude * k, ay = a.latitude, bx = b.longitude * k, by = b.latitude, px = p.longitude * k, py = p.latitude;
  final dx = bx - ax, dy = by - ay;
  final l2 = dx * dx + dy * dy;
  var t = l2 == 0 ? 0.0 : ((px - ax) * dx + (py - ay) * dy) / l2;
  t = t.clamp(0.0, 1.0);
  final q = LatLng(ay + t * dy, (ax + t * dx) / k);
  return (meter(p, q), t);
}

/// Macht aus einem aufgezeichneten Fußweg eine Route zum Nachgehen.
Fahrweg ausPfad(List<LatLng> pfad) {
  var m = 0.0;
  for (var i = 1; i < pfad.length; i++) {
    m += meter(pfad[i - 1], pfad[i]);
  }
  return Fahrweg(
    List.of(pfad),
    [
      Schritt(punkt: pfad.first, index: 0, typ: 'depart', richtung: '', strasse: ''),
      Schritt(punkt: pfad.last, index: pfad.length - 1, typ: 'arrive', richtung: '', strasse: ''),
    ],
    m,
    m / 1.2,
    Modus.fuss,
    aufgezeichnet: true,
  );
}
