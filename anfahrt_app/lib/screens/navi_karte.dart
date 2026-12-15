import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import 'package:material_ui/material_ui.dart';

import 'karte.dart' show KartenArt;

/// Vektorkarte (MapLibre) für die Navigation: echte 3D-Fahrsicht, gedreht in
/// Fahrtrichtung, mit wenig Datenverbrauch. Kartendaten: OpenFreeMap
/// (OpenStreetMap), Satellit: Esri.
const strassenStil = 'https://tiles.openfreemap.org/styles/liberty';

final String satellitStil = jsonEncode({
  'version': 8,
  'sources': {
    'satellit': {
      'type': 'raster',
      'tiles': ['https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}'],
      'tileSize': 256,
      'maxzoom': 19,
      'attribution': 'Esri, Maxar, Earthstar Geographics',
    },
    'strassen': {
      'type': 'raster',
      'tiles': ['https://server.arcgisonline.com/ArcGIS/rest/services/Reference/World_Transportation/MapServer/tile/{z}/{y}/{x}'],
      'tileSize': 256,
      'maxzoom': 19,
    },
  },
  'layers': [
    {'id': 'satellit', 'type': 'raster', 'source': 'satellit'},
    {'id': 'strassen', 'type': 'raster', 'source': 'strassen'},
  ],
});

String naviQuelle(KartenArt art) =>
    art == KartenArt.satellit ? 'Bild: Esri, Maxar, Earthstar Geographics' : '© OpenFreeMap · © OpenMapTiles · Daten © OpenStreetMap';

/// Ein Punkt auf der Karte mit Symbol.
class NaviMarker {
  const NaviMarker(this.punkt, this.bild);
  final LatLng punkt;

  /// Name eines Symbols aus [NaviKarte.symbole], z. B. 'park', 'tuer', 'ziel', 'st3'.
  final String bild;
}

/// Wohin die Kamera schauen soll.
class NaviKamera {
  const NaviKamera(this.ziel, {required this.zoom, this.richtung = 0, this.neigung = 0, this.obenFrei = 0, this.untenFrei = 0});
  final LatLng ziel;
  final double zoom, richtung, neigung;

  /// Freiraum oben/unten in Pixeln: Die eigene Position rückt dadurch nach unten.
  final double obenFrei, untenFrei;

  @override
  bool operator ==(Object other) =>
      other is NaviKamera && other.ziel == ziel && other.zoom == zoom && other.richtung == richtung && other.neigung == neigung && other.obenFrei == obenFrei && other.untenFrei == untenFrei;
  @override
  int get hashCode => Object.hash(ziel, zoom, richtung, neigung, obenFrei, untenFrei);
}

class NaviKarte extends StatefulWidget {
  const NaviKarte({
    super.key,
    required this.art,
    required this.start,
    required this.kamera,
    required this.folgen,
    required this.onGeste,
    this.position,
    this.richtung = 0,
    this.route = const [],
    this.routeZuFuss = false,
    this.pfad = const [],
    this.gepunktet = const [],
    this.gestrichelt = const [],
    this.marker = const [],
  });

  final KartenArt art;
  final LatLng start;
  final NaviKamera? kamera;
  final bool folgen;
  final VoidCallback onGeste;
  final LatLng? position;
  final double richtung;
  final List<LatLng> route;
  final bool routeZuFuss;
  final List<LatLng> pfad; // aufgezeichneter Fußweg
  final List<LatLng> gepunktet; // Parkplatz → Eingang (ohne aufgezeichneten Weg)
  final List<LatLng> gestrichelt; // Luftlinie zum Eingang
  final List<NaviMarker> marker;

  @override
  State<NaviKarte> createState() => _NaviKarteState();
}

class _NaviKarteState extends State<NaviKarte> {
  ml.MapLibreMapController? _c;
  bool _stilDa = false;
  final Map<String, String> _gesendet = {}; // zuletzt gesendete GeoJSON je Quelle
  NaviKamera? _letzteKamera;
  EdgeInsets? _letzteRaender;

  static ml.LatLng _ml(LatLng p) => ml.LatLng(p.latitude, p.longitude);

  static Map<String, dynamic> _linie(List<LatLng> l) => {
        'type': 'FeatureCollection',
        'features': [
          if (l.length > 1)
            {
              'type': 'Feature',
              'properties': <String, dynamic>{},
              'geometry': {
                'type': 'LineString',
                'coordinates': [for (final p in l) [p.longitude, p.latitude]],
              },
            },
        ],
      };

  static Map<String, dynamic> _punkte(List<(LatLng, Map<String, dynamic>)> l) => {
        'type': 'FeatureCollection',
        'features': [
          for (final (p, props) in l)
            {
              'type': 'Feature',
              'properties': props,
              'geometry': {'type': 'Point', 'coordinates': [p.longitude, p.latitude]},
            },
        ],
      };

  Map<String, Map<String, dynamic>> get _daten => {
        'pfad': _linie(widget.pfad),
        'gepunktet': _linie(widget.gepunktet),
        'gestrichelt': _linie(widget.gestrichelt),
        'route': _linie(widget.route),
        'marker': _punkte([for (final m in widget.marker) (m.punkt, {'bild': m.bild})]),
        'ich': _punkte([if (widget.position != null) (widget.position!, {'rot': widget.richtung})]),
      };

  Future<void> _stilGeladen() async {
    final c = _c;
    if (c == null) return;
    _gesendet.clear();
    final symbole = await _symbole(widget.marker);
    for (final e in symbole.entries) {
      await c.addImage(e.key, e.value, false, _px);
    }
    final d = _daten;
    for (final e in d.entries) {
      await c.addGeoJsonSource(e.key, e.value);
      _gesendet[e.key] = jsonEncode(e.value);
    }
    const rund = {'lineCap': 'round', 'lineJoin': 'round'};
    await c.addLineLayer('pfad', 'pfad', ml.LineLayerProperties(lineColor: '#E8601A', lineWidth: 5, lineOpacity: .75, lineCap: rund['lineCap'], lineJoin: rund['lineJoin']));
    await c.addLineLayer('gepunktet', 'gepunktet', const ml.LineLayerProperties(lineColor: '#E8601A', lineWidth: 4, lineDasharray: [0.1, 2], lineCap: 'round'));
    await c.addLineLayer('gestrichelt', 'gestrichelt', const ml.LineLayerProperties(lineColor: '#E8601A', lineWidth: 4, lineDasharray: [2, 1.5]));
    await c.addLineLayer('route', 'route-rand', const ml.LineLayerProperties(lineColor: '#FFFFFF', lineWidth: 13, lineCap: 'round', lineJoin: 'round'));
    await c.addLineLayer('route', 'route', _routeStil());
    await c.addSymbolLayer('marker', 'marker', const ml.SymbolLayerProperties(
      iconImage: ['get', 'bild'],
      iconAllowOverlap: true,
      iconIgnorePlacement: true,
      iconPitchAlignment: 'viewport',
    ));
    await c.addSymbolLayer('ich', 'ich', const ml.SymbolLayerProperties(
      iconImage: 'ich',
      iconRotate: ['get', 'rot'],
      iconRotationAlignment: 'map',
      iconPitchAlignment: 'map',
      iconAllowOverlap: true,
      iconIgnorePlacement: true,
    ));
    _stilDa = true;
    _letzteKamera = null;
    _letzteRaender = null;
    _aktualisieren(sofort: true);
  }

  ml.LineLayerProperties _routeStil() => widget.routeZuFuss
      ? const ml.LineLayerProperties(lineColor: '#E8601A', lineWidth: 6, lineDasharray: [0.1, 1.8], lineCap: 'round', lineJoin: 'round')
      : const ml.LineLayerProperties(lineColor: '#1F5FD6', lineWidth: 9, lineCap: 'round', lineJoin: 'round');

  @override
  void didUpdateWidget(NaviKarte alt) {
    super.didUpdateWidget(alt);
    if (alt.art != widget.art) {
      _stilDa = false;
      _c?.setStyle(widget.art == KartenArt.satellit ? satellitStil : strassenStil);
      return;
    }
    if (!alt.folgen && widget.folgen) _letzteKamera = null; // „Zentrieren“: sofort wieder hinspringen
    if (alt.routeZuFuss != widget.routeZuFuss && _stilDa) {
      _c?.removeLayer('route').then((_) => _c?.addLineLayer('route', 'route', _routeStil(), belowLayerId: 'marker'));
    }
    if (alt.marker.length != widget.marker.length && _stilDa) {
      _symbole(widget.marker).then((s) async {
        for (final e in s.entries) {
          await _c?.addImage(e.key, e.value, false, _px);
        }
      });
    }
    _aktualisieren();
  }

  Future<void> _aktualisieren({bool sofort = false}) async {
    final c = _c;
    if (c == null || !_stilDa) return;
    for (final e in _daten.entries) {
      final j = jsonEncode(e.value);
      if (_gesendet[e.key] == j) continue;
      _gesendet[e.key] = j;
      await c.setGeoJsonSource(e.key, e.value);
    }
    final k = widget.kamera;
    if (k == null || !widget.folgen || k == _letzteKamera) return;
    final raender = EdgeInsets.only(top: k.obenFrei, bottom: k.untenFrei);
    if (raender != _letzteRaender) {
      _letzteRaender = raender;
      await c.updateContentInsets(raender, !sofort);
    }
    _letzteKamera = k;
    final ziel = ml.CameraUpdate.newCameraPosition(ml.CameraPosition(target: _ml(k.ziel), zoom: k.zoom, bearing: k.richtung, tilt: k.neigung));
    if (sofort) {
      await c.moveCamera(ziel);
    } else {
      await c.animateCamera(ziel, duration: const Duration(milliseconds: 900));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      // Wischt man selbst auf der Karte, folgt sie nicht mehr automatisch.
      onPointerDown: (_) => widget.onGeste(),
      child: ml.MapLibreMap(
        styleString: widget.art == KartenArt.satellit ? satellitStil : strassenStil,
        initialCameraPosition: ml.CameraPosition(target: _ml(widget.start), zoom: 15),
        onMapCreated: (c) => _c = c,
        onStyleLoadedCallback: _stilGeladen,
        compassEnabled: false,
        attributionEnabled: false,
        logoEnabled: false,
        myLocationEnabled: false,
        minMaxZoomPreference: const ml.MinMaxZoomPreference(4, 20),
      ),
    );
  }
}

// ------------------------------------------------------------------ Symbole

const _blau = Color(0xFF1F5FD6);
const _orange = Color(0xFFE8601A);

@visibleForTesting
Future<Map<String, Uint8List>> naviSymbole(List<NaviMarker> marker) => _symbole(marker);

Future<Map<String, Uint8List>> _symbole(List<NaviMarker> marker) async {
  final r = <String, Uint8List>{
    'ich': await _ich(),
    'park': await _kachel(_blau, text: 'P'),
    'tuer': await _kachel(_orange, icon: Icons.door_front_door),
    'ziel': await _kachel(_blau, icon: Icons.flag),
  };
  for (final m in marker) {
    if (m.bild.startsWith('st') && !r.containsKey(m.bild)) r[m.bild] = await _station(m.bild.substring(2));
  }
  return r;
}

const _px = 3.0; // Symbole in hoher Auflösung zeichnen

Future<Uint8List> _png(double groesse, void Function(Canvas c) malen) async {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec)..scale(_px);
  malen(c);
  final bild = await rec.endRecording().toImage((groesse * _px).round(), (groesse * _px).round());
  final b = await bild.toByteData(format: ui.ImageByteFormat.png);
  return b!.buffer.asUint8List();
}

void _text(Canvas c, String t, Offset mitte, {required double groesse, Color farbe = Colors.white, String? schrift, FontWeight dicke = FontWeight.w900}) {
  final tp = TextPainter(
    text: TextSpan(text: t, style: TextStyle(color: farbe, fontSize: groesse, fontWeight: dicke, fontFamily: schrift)),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(c, mitte - Offset(tp.width / 2, tp.height / 2));
}

Future<Uint8List> _kachel(Color farbe, {String? text, IconData? icon}) => _png(44, (c) {
      final r = RRect.fromRectAndRadius(const Rect.fromLTWH(3, 3, 38, 38), const Radius.circular(10));
      c.drawRRect(r.shift(const Offset(0, 1.5)), Paint()..color = Colors.black26..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2));
      c.drawRRect(r, Paint()..color = farbe);
      c.drawRRect(r, Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = 2.5);
      if (text != null) _text(c, text, const Offset(22, 22), groesse: 21);
      if (icon != null) _text(c, String.fromCharCode(icon.codePoint), const Offset(22, 22), groesse: 24, schrift: icon.fontFamily, dicke: FontWeight.normal);
    });

Future<Uint8List> _station(String nr) => _png(26, (c) {
      c.drawCircle(const Offset(13, 13), 12, Paint()..color = Colors.white);
      c.drawCircle(const Offset(13, 13), 10, Paint()..color = _orange);
      _text(c, nr, const Offset(13, 13), groesse: 11, dicke: FontWeight.w800);
    });

/// Eigene Position: Pfeil in Fahrtrichtung.
Future<Uint8List> _ich() => _png(52, (c) {
      c.drawCircle(const Offset(26, 27), 22, Paint()..color = Colors.black38..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
      c.drawCircle(const Offset(26, 26), 22, Paint()..color = Colors.white);
      final pfeil = Path()
        ..moveTo(26, 9)
        ..lineTo(39, 39)
        ..lineTo(26, 32)
        ..lineTo(13, 39)
        ..close();
      c.drawPath(pfeil, Paint()..color = _blau);
    });
