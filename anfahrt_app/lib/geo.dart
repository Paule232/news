import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

const userAgent = 'Arrivo/0.9.12 (Android-App fuer die ambulante Pflege)';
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

/// [richtung]: aktuelle Fahrtrichtung in Grad. Dann beginnt die Route in
/// diese Richtung (kein „Bitte wenden“, nur weil das GPS kurz danebenlag).
Future<Fahrweg> routeHolen(LatLng von, LatLng nach, Modus m, {double? richtung}) async {
  final profil = m == Modus.auto ? 'routed-car/route/v1/driving' : 'routed-foot/route/v1/foot';
  Future<Map<String, dynamic>> holen(bool mitRichtung) async {
    final uri = Uri.parse('https://routing.openstreetmap.de/$profil/'
        '${von.longitude},${von.latitude};${nach.longitude},${nach.latitude}'
        '?overview=full&geometries=geojson&steps=true'
        '${mitRichtung ? '&bearings=${richtung!.round() % 360},60;&radiuses=50;' : ''}');
    final r = await http.get(uri, headers: {'User-Agent': userAgent}).timeout(const Duration(seconds: 20));
    if (r.statusCode != 200 && !(mitRichtung && r.statusCode == 400)) throw Exception('Routenserver antwortet nicht (${r.statusCode})');
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  var j = await holen(richtung != null);
  // Passt keine Straße zur Fahrtrichtung (z. B. auf einem Parkplatz), ohne Richtung nochmal.
  if (richtung != null && (j['code'] != 'Ok' || (j['routes'] as List? ?? []).isEmpty)) j = await holen(false);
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

// ---------------------------------------------------------------------------
// Robuste Adresssuche für die Navigation

/// Ergebnis der Adresssuche: [ungefaehr] heißt, dass nur Straße oder Ort
/// gefunden wurden, nicht das Haus.
class Fundort {
  Fundort(this.punkt, this.name, {this.ungefaehr = false});
  final LatLng punkt;
  final String name;
  final bool ungefaehr;
}

class SucheNichtErreichbar implements Exception {
  @override
  String toString() => 'Keine Internetverbindung zum Suchdienst.';
}

/// Zerlegte Adresse: "Hauptstr. 5a, 2. OG, 12345 Musterstadt".
class AdressTeile {
  AdressTeile({required this.strasse, this.nr, this.plz, this.ort});
  final String strasse;
  final String? nr, plz, ort;

  String get zeile => [
        [strasse, ?nr].join(' '),
        [?plz, ?ort].join(' '),
      ].where((s) => s.trim().isNotEmpty).join(', ');
}

/// Räumt eine frei eingetippte Adresse auf: Stockwerk, Wohnung, Klammern,
/// "c/o" fliegen raus, "Str." wird zu "Straße".
String adresseAufraeumen(String a) {
  var s = a.replaceAll(RegExp(r'\([^)]*\)'), ' ').replaceAll('\n', ', ');
  final teile = s.split(RegExp(r'[,;]')).map((t) => t.trim()).where((t) => t.isNotEmpty).where((t) {
    final l = t.toLowerCase();
    if (RegExp(r'^(c/o|bei |z\. ?hd)').hasMatch(l)) return false;
    if (RegExp(r'\b(\d+\.?\s*(og|etage|stock)|eg|ug|dg|og|hinterhaus|vorderhaus|seiteneingang|hh|whg\.?|wohnung|app\.?|apartment|zimmer|klingel)\b').hasMatch(l) &&
        !RegExp(r'\d{5}').hasMatch(l) &&
        !RegExp(r'(stra(ß|ss)e|str\.|weg|platz|gasse|allee|ring|damm)\b').hasMatch(l)) {
      return false;
    }
    if (RegExp(r'^(deutschland|germany|de|österreich|schweiz)$').hasMatch(l)) return false;
    return true;
  }).toList();
  s = teile.join(', ');
  s = s.replaceAllMapped(RegExp(r'([a-zäöüß])str\.(?=\s|,|$)', caseSensitive: false), (m) => '${m[1]}straße');
  s = s.replaceAllMapped(RegExp(r'\bStr\.(?=\s|,|$)'), (_) => 'Straße');
  s = s.replaceAll(RegExp(r'\s+'), ' ').replaceAll(' ,', ',').trim();
  return s;
}

AdressTeile? adresseZerlegen(String a) {
  final s = adresseAufraeumen(a);
  final plzOrt = RegExp(r'(\d{4,5})\s+([^,\d][^,]*)').firstMatch(s);
  final teile = s.split(',').map((t) => t.trim()).where((t) => t.isNotEmpty).toList();
  if (teile.isEmpty) return null;
  // Straße mit Hausnummer: "Hauptstraße 5a", "Am Bach 12-14", "Kirchgasse 1 b"
  String? strasse, nr;
  for (final t in teile) {
    if (plzOrt != null && t.contains(plzOrt.group(1)!)) continue;
    final m = RegExp(r'^(.*?[^\d\s])\s*(\d+\s?[a-zA-Z]?(?:\s?[-/]\s?\d+\s?[a-zA-Z]?)?)$').firstMatch(t);
    if (m != null) {
      strasse = m.group(1)!.trim();
      nr = m.group(2)!.replaceAll(' ', '');
    } else {
      strasse ??= t;
    }
    break;
  }
  String? ort = plzOrt?.group(2)?.trim();
  if (ort == null && teile.length > 1) ort = teile.last;
  if (strasse == null || strasse == ort) return null;
  if (nr == null && plzOrt == null && teile.length == 1) return null; // nur ein Ortsname
  return AdressTeile(strasse: strasse, nr: nr, plz: plzOrt?.group(1), ort: ort);
}

Future<List<Treffer>> _photon(String q) async {
  final uri = Uri.https('photon.komoot.io', '/api/', {'q': q, 'limit': '5', 'lang': 'de'});
  final r = await http.get(uri, headers: {'User-Agent': userAgent}).timeout(const Duration(seconds: 12));
  if (r.statusCode != 200) throw Exception('Photon ${r.statusCode}');
  final f = (jsonDecode(r.body) as Map<String, dynamic>)['features'] as List;
  return [
    for (final e in f)
      if (const ['DE', 'AT', 'CH'].contains((e['properties'] as Map)['countrycode']))
        Treffer(
          [for (final k in ['name', 'street', 'housenumber', 'postcode', 'city']) ?(e['properties'] as Map)[k]].join(' '),
          LatLng((((e['geometry'] as Map)['coordinates'] as List)[1] as num).toDouble(), (((e['geometry'] as Map)['coordinates'] as List)[0] as num).toDouble()),
        ),
  ];
}

Future<List<Treffer>> _nominatimStrukturiert(AdressTeile a) async {
  final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
    'street': [?a.nr, a.strasse].join(' '),
    'postalcode': ?a.plz,
    'city': ?a.ort,
    'format': 'jsonv2',
    'limit': '3',
    'accept-language': 'de',
    'countrycodes': 'de,at,ch',
  });
  final r = await http.get(uri, headers: {'User-Agent': userAgent}).timeout(const Duration(seconds: 15));
  if (r.statusCode != 200) throw Exception('Suche nicht möglich (${r.statusCode})');
  return [
    for (final e in jsonDecode(r.body) as List)
      Treffer(e['display_name'] as String, LatLng(double.parse(e['lat'] as String), double.parse(e['lon'] as String))),
  ];
}

/// Sucht eine Adresse in mehreren Stufen: erst genau (zwei Suchdienste),
/// dann nur Straße und Ort, zuletzt nur der Ort.
Future<Fundort?> adresseFinden(String adresse) async {
  final sauber = adresseAufraeumen(adresse);
  final teile = adresseZerlegen(adresse);
  var erreicht = false;

  Future<Fundort?> versuch(Future<List<Treffer>> Function() suche, {bool ungefaehr = false}) async {
    try {
      final t = await suche();
      erreicht = true;
      return t.isEmpty ? null : Fundort(t.first.punkt, t.first.name, ungefaehr: ungefaehr);
    } catch (_) {
      return null;
    }
  }

  final stufen = <(Future<List<Treffer>> Function(), bool)>[
    (() => adresseSuchen(sauber), false),
    if (teile != null) (() => _nominatimStrukturiert(teile), false),
    (() => _photon(sauber), false),
    if (teile != null && teile.nr != null)
      (() => adresseSuchen(AdressTeile(strasse: teile.strasse, plz: teile.plz, ort: teile.ort).zeile), true),
    if (teile != null && (teile.plz != null || teile.ort != null)) (() => adresseSuchen([?teile.plz, ?teile.ort].join(' ')), true),
  ];
  for (final (suche, ungefaehr) in stufen) {
    final f = await versuch(suche, ungefaehr: ungefaehr);
    if (f != null) return f;
  }
  if (!erreicht) throw SucheNichtErreichbar();
  return null;
}
