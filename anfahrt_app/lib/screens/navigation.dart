import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_tts/flutter_tts.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../geo.dart';
import '../main.dart';
import '../model.dart';
import '../sicherheit.dart';
import '../tour.dart';
import '../standort.dart';
import 'detail.dart';
import 'karte.dart';
import 'navi_karte.dart';

enum Phase { start, auto, fuss, da }

/// Navigation in zwei Teilen: mit dem Auto zum Parkplatz, dann zu Fuß zum Eingang.
class NavigationScreen extends StatefulWidget {
  const NavigationScreen({super.key, required this.klient, this.inTour = false});
  final Klient klient;

  /// Teil der geplanten Tour: an der Tür geht es mit „Fertig – weiter“ zum Nächsten.
  final bool inTour;
  @override
  State<NavigationScreen> createState() => _NavigationScreenState();
}

class _NavigationScreenState extends State<NavigationScreen> {
  // Immer den aktuellen Stand aus dem Speicher nehmen (z. B. Fotos, die nachträglich dazukamen).
  Klient get k => store.finde(widget.klient.id) ?? widget.klient;
  final tts = FlutterTts();
  StreamSubscription<Position>? _sub;

  Phase phase = Phase.start;
  LatLng? ziel; // Ziel der aktuellen Phase
  bool zielIstParkplatz = false;
  Fahrweg? route;
  int idx = 0;
  double entlang = 0;
  int abseits = 0;
  DateTime letzteNeuberechnung = DateTime(2000);
  bool berechnet = false;
  final Map<int, Set<int>> angesagt = {};

  LatLng? pos;
  double richtung = 0, tempo = 0, genau = 999;
  bool folgen = true;
  bool stumm = false;
  String? fehler;
  bool codeSichtbar = false;
  bool zielFotoZu = false; // Ziel-Foto weggetippt
  // Fotostellen auf dem aufgezeichneten Weg, mit Position entlang des Wegs
  List<({Foto foto, double bei})> stationen = [];
  int stationGezeigt = -1;
  bool vomWeg = false;
  KartenArt art = KartenArt.strasse;
  bool ankunftGesagt = false;

  /// Gekippte Fahrsicht beim Autofahren; die Wahl bleibt für die nächste Fahrt.
  static bool dreiD = true;
  bool get gekippt => dreiD && phase == Phase.auto;

  @override
  void initState() {
    super.initState();
    // Meldungen vom vorigen Bildschirm (z. B. „… entfernt“) nicht in die Navigation mitnehmen
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ScaffoldMessenger.of(context).clearSnackBars();
    });
    Sicherheit.navigationen++; // während der Navigation nicht sperren
    WakelockPlus.enable();
    tts.setLanguage('de-DE');
    _starten();
  }

  @override
  void dispose() {
    Sicherheit.navigationen--;
    _sub?.cancel();
    tts.stop();
    WakelockPlus.disable();
    super.dispose();
  }

  // ------------------------------------------------------------------ Ablauf

  Future<void> _starten() async {
    final f = await standortErlauben();
    if (f != null) {
      setState(() => fehler = f);
      return;
    }
    // Ziel der Autofahrt bestimmen
    if (k.park != null) {
      ziel = k.park;
      zielIstParkplatz = true;
    } else if (k.ein != null) {
      ziel = k.ein;
    } else if (k.adrPunkt != null) {
      ziel = k.adrPunkt;
    } else {
      try {
        final f = await adresseFinden(k.adr);
        if (f == null) {
          setState(() => fehler = 'Die Adresse „${k.adr}“ wurde nicht gefunden. Bitte Adresse prüfen (Straße, Hausnummer, PLZ, Ort) '
              'oder beim Klienten Parkplatz bzw. Eingang auf der Karte setzen.');
          return;
        }
        ziel = f.punkt;
        if (f.ungefaehr && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            duration: const Duration(seconds: 8),
            content: Text('Hausnummer nicht gefunden – Arrivo fährt zu „${f.name.split(',').take(2).join(',')}“. Vor Ort bitte Parkplatz setzen.'),
          ));
        }
      } on SucheNichtErreichbar {
        setState(() => fehler = 'Adresssuche nicht erreichbar. Ist mobiles Internet an?');
        return;
      }
    }
    _sub = positionen(titel: 'Navigation läuft', text: 'Anfahrt zu ${k.titel}').listen(_neuePosition, onError: (_) => setState(() => fehler = 'Kein GPS-Signal.'));
  }

  Future<void> _sag(String text) async {
    if (stumm) return;
    await tts.stop();
    await tts.speak(text);
  }

  Future<void> _routeBerechnen(Modus m) async {
    final von = pos!;
    letzteNeuberechnung = DateTime.now();
    try {
      // Beim Fahren die Fahrtrichtung mitgeben: Die Route startet dann nach vorn.
      final r = await routeHolen(von, ziel!, m, richtung: m == Modus.auto && tempo > 3 ? richtung : null);
      if (!mounted) return;
      setState(() {
        route = r;
        idx = 0;
        entlang = 0;
        abseits = 0;
        angesagt.clear();
        fehler = null;
      });
      if (m == Modus.auto && !ankunftGesagt) {
        ankunftGesagt = true;
        final an = DateTime.now().add(Duration(seconds: r.sekunden.round()));
        _sag('Ankunft etwa um ${an.hour} Uhr ${an.minute == 0 ? '' : an.minute}.');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => fehler = m == Modus.auto ? 'Route konnte nicht berechnet werden. Ist Internet an?' : null);
    }
  }

  void _neuePosition(Position p) {
    final neu = LatLng(p.latitude, p.longitude);
    setState(() {
      pos = neu;
      tempo = p.speed;
      genau = p.accuracy;
      if (p.speed > 1.5 && p.heading >= 0) richtung = p.heading;
    });

    if (phase == Phase.start) {
      // Schon in der Nähe des Parkplatzes? Dann direkt zu Fuß weiter.
      if (zielIstParkplatz && k.ein != null && meter(neu, ziel!) < 80) {
        _zuFuss(ansage: false);
      } else {
        phase = Phase.auto;
        final (nr, gesamt) = touren.stand(store);
        _sag('${widget.inTour ? 'Patient $nr von $gesamt: ${k.titel}. ' : ''}'
            'Die Route zu ${zielIstParkplatz ? 'dem Parkplatz' : k.ein != null ? 'dem Eingang' : 'der Adresse'} wird berechnet.');
        _routeBerechnen(Modus.auto);
      }
      _kamera();
      return;
    }
    if (phase == Phase.da) return;

    final rest = meter(neu, ziel!);
    // Angekommen?
    if ((phase == Phase.auto && rest < 35) || (phase == Phase.fuss && rest < 12)) {
      _angekommen();
      return;
    }

    final r = route;
    if (r != null) {
      final a = aufRoute(r, neu, idx);
      idx = a.index;
      entlang = a.entlang;
      // Von der Route abgekommen? Nach drei Messungen neu berechnen.
      final grenze = phase == Phase.auto ? 45 : 30;
      if (a.abstand > grenze && p.accuracy < 40) {
        abseits++;
      } else {
        abseits = 0;
      }
      if (r.aufgezeichnet) {
        final weg = a.abstand > 25 && p.accuracy < 30;
        if (weg != vomWeg) setState(() => vomWeg = weg);
        _stationPruefen(neu);
      } else if (abseits >= 3 && DateTime.now().difference(letzteNeuberechnung).inSeconds > 12) {
        _sag('Route wird neu berechnet.');
        _routeBerechnen(phase == Phase.auto ? Modus.auto : Modus.fuss);
      } else {
        _ansagen(r);
      }
    }
    _kamera();
  }

  /// Fotostelle erreicht? Dann Foto groß zeigen und Hinweis ansagen.
  void _stationPruefen(LatLng neu) {
    for (var i = stationGezeigt + 1; i < stationen.length; i++) {
      final s = stationen[i];
      if (s.bei - entlang < 8 || meter(neu, s.foto.punkt!) < 10) {
        setState(() => stationGezeigt = i);
        _sag(s.foto.notiz.isNotEmpty ? s.foto.notiz : 'Fotostelle ${i + 1}.');
        return;
      }
    }
  }

  /// Nächstes Manöver nach der aktuellen Position.
  ({Schritt schritt, int nr, double abstand})? _naechster(Fahrweg r) {
    for (var i = 1; i < r.schritte.length; i++) {
      final s = r.schritte[i];
      if (s.index > idx || (s.istZiel)) {
        return (schritt: s, nr: i, abstand: math.max(0, r.kum[s.index] - entlang));
      }
    }
    return null;
  }

  void _ansagen(Fahrweg r) {
    final n = _naechster(r);
    if (n == null) return;
    final stufen = r.modus == Modus.auto ? [500, 150, 25] : [40, 10];
    final schon = angesagt.putIfAbsent(n.nr, () => {});
    for (var i = 0; i < stufen.length; i++) {
      final st = stufen[i];
      final naechsteStufe = i + 1 < stufen.length ? stufen[i + 1] : -1;
      if (n.abstand <= st && n.abstand > naechsteStufe && !schon.contains(st)) {
        schon.addAll(stufen.where((x) => x >= st)); // größere Stufen nicht nachholen
        final s = n.schritt;
        if (s.richtung == 'uturn' && r.modus == Modus.auto && tempo > 4) {
          // Mitten in der Fahrt „wenden“ ist fast immer ein GPS-Ausreißer:
          // nicht ansagen, sondern die Route in Fahrtrichtung neu holen.
          if (DateTime.now().difference(letzteNeuberechnung).inSeconds > 15) _routeBerechnen(Modus.auto);
          return;
        }
        if (s.istZiel) {
          // Ankunft sagt _angekommen() an
          if (i < stufen.length - 1) _sag('${streckeGesprochen(n.abstand)} ${zielIstParkplatz && phase == Phase.auto ? 'erreichst du den Parkplatz' : 'erreichst du das Ziel'}.');
          return;
        }
        final str = s.strasse.isNotEmpty && r.modus == Modus.auto ? ', ${s.strasse}' : '';
        final t = s.text(r.modus);
        _sag(i == stufen.length - 1 ? 'Jetzt ${t[0].toLowerCase()}${t.substring(1)}$str.' : '${streckeGesprochen(n.abstand)} ${t[0].toLowerCase()}${t.substring(1)}$str.');
        return;
      }
    }
  }

  void _angekommen() {
    if (phase == Phase.auto && zielIstParkplatz && k.ein != null) {
      _zuFuss(ansage: true);
    } else {
      final amEingang = k.ein != null && ziel == k.ein;
      setState(() {
        phase = Phase.da;
        route = null;
      });
      final teile = <String>[
        amEingang ? 'Du bist am Eingang.' : 'Du bist angekommen.',
        if (k.klingel.isNotEmpty) 'Klingel: ${k.klingel}.',
        if (k.etage.isNotEmpty) 'Etage: ${k.etage}.',
      ];
      _sag(teile.join(' '));
      _kamera();
    }
  }

  void _zuFuss({required bool ansage}) {
    setState(() {
      phase = Phase.fuss;
      ziel = k.ein;
      route = null;
      folgen = true;
      art = KartenArt.satellit; // zu Fuß sieht man Häuser und Wege besser
    });
    if (k.pfad.length >= 2) {
      // Selbst aufgezeichneten Weg nachgehen
      final r = ausPfad(k.pfad);
      // Reihenfolge wie vom Nutzer festgelegt (Fotos ordnen), nicht nach Lage sortieren
      final st = [for (final f in k.stationen) (foto: f, bei: aufRoute(r, f.punkt!, 0).entlang)];
      setState(() {
        route = r;
        idx = 0;
        entlang = 0;
        stationen = st;
        stationGezeigt = -1;
      });
      if (ansage) {
        _sag('Parkplatz erreicht. Jetzt zu Fuß dem gespeicherten Weg folgen, etwa ${strecke(r.laenge).replaceAll(' m', ' Meter')}.'
            '${st.isNotEmpty ? ' Unterwegs gibt es ${st.length == 1 ? 'eine Fotostelle' : '${st.length} Fotostellen'}.' : ''}');
      }
      if (pos != null) _stationPruefen(pos!);
      _kamera();
      return;
    }
    if (ansage) {
      _sag('Parkplatz erreicht. Jetzt zu Fuß zum Eingang, etwa ${strecke(meter(pos!, k.ein!)).replaceAll(' m', ' Meter')}. ${k.weg}');
    }
    // Fußweg berechnen; bei sehr kurzen Wegen reicht die Luftlinie.
    if (meter(pos!, k.ein!) > 60) {
      _routeBerechnen(Modus.fuss).then((_) {
        final r = route;
        if (r != null && pos != null && r.laenge > 3 * meter(pos!, k.ein!) + 50) {
          // Umweg über die Straße? Lieber Luftlinie und Wegbeschreibung zeigen.
          setState(() => route = null);
        }
      });
    }
    _kamera();
  }

  /// Die Kamera folgt über [_kameraZiel] im build; hier nur neu zeichnen.
  void _kamera() {
    if (mounted) setState(() {});
  }

  /// Blickrichtung: beim Fahren die GPS-Richtung, im Stand die Richtung der Route
  /// (sonst zeigt die Karte im Stand stur nach Norden).
  double get _blick {
    if (tempo > 1.5) return richtung;
    final r = route, p = pos;
    if (r == null || p == null || phase != Phase.auto) return richtung;
    for (var j = idx + 1; j < r.punkte.length; j++) {
      if (r.kum[j] - entlang >= 25 || j == r.punkte.length - 1) {
        if (meter(p, r.punkte[j]) < 3) break;
        return (const Distance().bearing(p, r.punkte[j]) + 360) % 360;
      }
    }
    return richtung;
  }

  NaviKamera? _kameraZiel(BuildContext context) {
    final p = pos;
    if (p == null) return null;
    final hoehe = MediaQuery.sizeOf(context).height;
    if (phase == Phase.auto) {
      final zoom = tempo > 20 ? 15.6 : tempo > 10 ? 16.4 : 17.0;
      return NaviKamera(p,
          zoom: zoom,
          richtung: _blick,
          neigung: gekippt ? 58 : 0,
          // in der Fahrsicht sitzt die eigene Position im unteren Drittel
          obenFrei: gekippt ? hoehe * .38 : hoehe * .12,
          untenFrei: 110);
    }
    return NaviKamera(p, zoom: 18.6, untenFrei: hoehe * .3);
  }

  // ------------------------------------------------------------------ Anzeige

  @override
  Widget build(BuildContext context) {
    final r = route;
    final restLinie = r == null ? <LatLng>[] : [if (pos != null) pos!, ...r.punkte.sublist(math.min(idx + 1, r.punkte.length))];

    return Scaffold(
      body: Stack(children: [
        NaviKarte(
          art: art,
          start: k.fahrZiel ?? k.adrPunkt ?? const LatLng(51.16, 10.45),
          kamera: _kameraZiel(context),
          folgen: folgen,
          onGeste: () {
            if (folgen && pos != null) setState(() => folgen = false);
          },
          position: pos,
          richtung: _blick,
          route: restLinie,
          routeZuFuss: phase == Phase.fuss,
          pfad: k.pfad.length >= 2 ? k.pfad : const [],
          gepunktet: k.pfad.length < 2 && k.park != null && k.ein != null ? [k.park!, k.ein!] : const [],
          gestrichelt: phase == Phase.fuss && r == null && pos != null && k.ein != null ? [pos!, k.ein!] : const [],
          marker: [
            if (k.park != null) NaviMarker(k.park!, 'park'),
            for (final (i, f) in k.stationen.indexed) NaviMarker(f.punkt!, 'st${i + 1}'),
            if (k.ein != null) NaviMarker(k.ein!, 'tuer'),
            if (k.park == null && k.ein == null && ziel != null) NaviMarker(ziel!, 'ziel'),
          ],
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _oben(),
              _zielFoto(),
            ]),
          ),
        ),
        Align(alignment: Alignment.bottomCenter, child: _unten()),
        if (!folgen && pos != null)
          Positioned(
            right: 12,
            bottom: phase == Phase.auto ? 130 : 330,
            child: FloatingActionButton.extended(
              heroTag: 'zentrieren',
              onPressed: () => setState(() => folgen = true),
              icon: const Icon(Icons.my_location),
              label: const Text('Zentrieren'),
            ),
          ),
      ]),
    );
  }

  Widget _karte({required Widget child, Color? farbe}) => Material(
        elevation: 4,
        color: farbe ?? const Color(0xFF16202C),
        borderRadius: BorderRadius.circular(16),
        child: Padding(padding: const EdgeInsets.fromLTRB(14, 12, 14, 12), child: child),
      );

  Widget _oben() {
    const weiss = TextStyle(color: Colors.white);
    if (fehler != null) {
      return _karte(
        farbe: const Color(0xFF8A2A12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(fehler!, style: weiss.copyWith(fontSize: 16, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            if (pos != null && ziel != null)
              FilledButton.tonal(onPressed: () => _routeBerechnen(phase == Phase.fuss ? Modus.fuss : Modus.auto), child: const Text('Nochmal versuchen')),
            FilledButton.tonal(
              onPressed: () => extern(context, (k.fahrZiel ?? k.adrPunkt) != null ? gmFahren((k.fahrZiel ?? k.adrPunkt)!) : gmAdresse(k.adr)),
              child: const Text('Google Maps'),
            ),
          ]),
        ]),
      );
    }
    if (phase == Phase.start || (phase == Phase.auto && route == null)) {
      return _karte(
        child: Row(children: [
          const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white)),
          const SizedBox(width: 14),
          Expanded(child: Text(pos == null ? 'Warte auf GPS …' : 'Route wird berechnet …', style: weiss.copyWith(fontSize: 18, fontWeight: FontWeight.w700))),
        ]),
      );
    }
    if (phase == Phase.fuss) {
      final r = route;
      final rest = r != null && r.aufgezeichnet ? math.max(0.0, r.kum.last - entlang) : (pos != null ? meter(pos!, k.ein!) : 0.0);
      final naechste = stationGezeigt + 1 < stationen.length ? stationen[stationGezeigt + 1] : null;
      final unter = vomWeg
          ? 'Du bist vom gespeicherten Weg abgekommen. Folge der orangen Linie.'
          : naechste != null
              ? 'In ${strecke(math.max(0, naechste.bei - entlang))}: ${naechste.foto.notiz.isNotEmpty ? naechste.foto.notiz : 'Fotostelle ${stationGezeigt + 2}'}'
              : k.weg;
      return _karte(
        farbe: const Color(0xFF9E3F0C),
        child: Row(children: [
          const Icon(Icons.directions_walk, color: Colors.white, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Noch ${strecke(rest)} zum Eingang', style: weiss.copyWith(fontSize: 22, fontWeight: FontWeight.w800)),
              if (unter.isNotEmpty) Text(unter, style: weiss.copyWith(fontSize: 15, fontWeight: vomWeg ? FontWeight.w700 : null), maxLines: 3, overflow: TextOverflow.ellipsis),
            ]),
          ),
        ]),
      );
    }
    if (phase == Phase.da) {
      return _karte(
        farbe: const Color(0xFF1D7A46),
        child: Row(children: [
          const Icon(Icons.check_circle, color: Colors.white, size: 40),
          const SizedBox(width: 12),
          Expanded(child: Text(k.ein != null ? 'Du bist am Eingang' : 'Angekommen', style: weiss.copyWith(fontSize: 22, fontWeight: FontWeight.w800))),
        ]),
      );
    }
    final n = _naechster(route!);
    if (n == null) return const SizedBox.shrink();
    if (n.schritt.richtung == 'uturn' && tempo > 4) {
      return _karte(
        child: Row(children: [
          const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white)),
          const SizedBox(width: 14),
          Expanded(child: Text('Route wird angepasst …', style: weiss.copyWith(fontSize: 18, fontWeight: FontWeight.w700))),
        ]),
      );
    }
    return _karte(
      child: Row(children: [
        Icon(n.schritt.istZiel ? Icons.local_parking : n.schritt.icon, color: Colors.white, size: 52),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(strecke(n.abstand), style: weiss.copyWith(fontSize: 30, fontWeight: FontWeight.w800, height: 1.05)),
            Text(n.schritt.istZiel ? (zielIstParkplatz ? 'Parkplatz' : 'Ziel') : n.schritt.text(Modus.auto),
                style: weiss.copyWith(fontSize: 18, fontWeight: FontWeight.w600)),
            if (n.schritt.strasse.isNotEmpty && !n.schritt.istZiel)
              Text(n.schritt.strasse, style: weiss.copyWith(fontSize: 15, color: Colors.white70), overflow: TextOverflow.ellipsis),
          ]),
        ),
      ]),
    );
  }

  /// Kurz vor der Ankunft (unter 400 m): kleines Foto vom Ziel oben rechts auf
  /// der Karte – vom Parkplatz, sonst vom Eingang bzw. Haus.
  Widget _zielFoto() {
    final r = route;
    Foto? f;
    String titel = '';
    final p = pos;
    if (!zielFotoZu && p != null) {
      final park = k.fotoVom('Parkplatz');
      final parkPunkt = k.park ?? (zielIstParkplatz ? ziel : null);
      // Noch zu fahren: Luftlinie zum Ziel oder Rest der Route – was zuerst unter 400 m fällt
      final rest = math.min(ziel == null ? double.infinity : meter(p, ziel!), r == null ? double.infinity : r.kum.last - entlang);
      if (phase == Phase.auto && rest < 400) {
        // Parkplatz-Foto hat Vorrang; sonst Eingang/Haus
        f = park ?? k.fotoVom('Eingang') ?? k.fotoVom('Hausansicht');
        titel = f == null ? '' : (f.typ == 'Parkplatz' ? 'Parkplatz' : f.typ);
      } else if (phase != Phase.auto && park != null && parkPunkt != null && meter(p, parkPunkt) < 60) {
        // Gerade am Parkplatz angekommen: Foto noch kurz stehen lassen
        f = park;
        titel = 'Parkplatz';
      }
    }
    final foto = f;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 400),
      child: foto == null
          ? const SizedBox.shrink()
          : Align(
              key: ValueKey(foto.datei),
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Material(
                  elevation: 6,
                  borderRadius: BorderRadius.circular(14),
                  clipBehavior: Clip.antiAlias,
                  child: GestureDetector(
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => FotoGross(fotos: k.fotosVom([foto.typ]).toList()))),
                    child: Stack(children: [
                      Image.file(store.fotoDatei(foto), width: 170, height: 120, fit: BoxFit.cover, cacheWidth: 510,
                          errorBuilder: (_, _, _) => const SizedBox(width: 170, height: 120)),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(8, 10, 8, 5),
                          decoration: const BoxDecoration(
                              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Colors.black87])),
                          child: Text(titel, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14)),
                        ),
                      ),
                      Positioned(
                        right: 2,
                        top: 2,
                        child: GestureDetector(
                          onTap: () => setState(() => zielFotoZu = true),
                          child: const CircleAvatar(radius: 13, backgroundColor: Colors.black54, child: Icon(Icons.close, size: 16, color: Colors.white)),
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
    );
  }

  Widget _unten() {
    final cs = Theme.of(context).colorScheme;
    final steuerung = Row(children: [
      IconButton.filledTonal(
        tooltip: stumm ? 'Ansagen einschalten' : 'Ansagen ausschalten',
        onPressed: () {
          setState(() => stumm = !stumm);
          if (stumm) tts.stop();
        },
        icon: Icon(stumm ? Icons.volume_off : Icons.volume_up),
      ),
      if (k.fotoVom('Parkplatz') != null) ...[
        const SizedBox(width: 6),
        IconButton.filledTonal(
          tooltip: 'Foto vom Parkplatz',
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => FotoGross(fotos: k.fotosVom(['Parkplatz']).toList()))),
          icon: const Icon(Icons.local_parking),
        ),
      ],
      const SizedBox(width: 6),
      IconButton.filledTonal(
        tooltip: art == KartenArt.satellit ? 'Straßenkarte' : 'Satellit',
        onPressed: () => setState(() => art = art == KartenArt.satellit ? KartenArt.strasse : KartenArt.satellit),
        icon: Icon(art == KartenArt.satellit ? Icons.map : Icons.satellite_alt),
      ),
      if (phase == Phase.auto) ...[
        const SizedBox(width: 6),
        IconButton.filledTonal(
          tooltip: dreiD ? 'Ansicht von oben' : '3D-Fahrsicht',
          onPressed: () {
            setState(() => dreiD = !dreiD);
            _kamera();
          },
          icon: Text(dreiD ? '2D' : '3D', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
        ),
      ],
      if (widget.inTour) ...[
        const SizedBox(width: 6),
        IconButton.filledTonal(tooltip: 'Patient überspringen', onPressed: _ueberspringen, icon: const Icon(Icons.skip_next)),
      ],
      const SizedBox(width: 6),
      Expanded(child: _restInfo()),
      FilledButton(
        style: FilledButton.styleFrom(backgroundColor: cs.error, minimumSize: const Size(48, 48)),
        onPressed: () => Navigator.pop(context),
        child: Text(widget.inTour ? 'Pause' : (phase == Phase.da ? 'Fertig' : 'Beenden')),
      ),
    ]);
    final naechster = widget.inTour ? _naechsterPatient() : null;
    final (nr, gesamt) = touren.stand(store);

    final zeigeTuer = phase == Phase.fuss || phase == Phase.da;
    final rt = route;
    final nahe = rt != null && rt.kum.last - entlang < 500;
    final fotos = k.fotosVom(phase == Phase.fuss ? ['Weg', 'Eingang', 'Hausansicht', 'Klingel'] : ['Eingang', 'Klingel', 'Hausansicht', 'Weg']).toList();

    return Material(
      elevation: 8,
      color: cs.surface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (phase == Phase.fuss && stationGezeigt >= 0 && stationGezeigt < stationen.length)
              _stationGross(stationen[stationGezeigt].foto, stationGezeigt)
            else if (zeigeTuer && fotos.isNotEmpty)
              SizedBox(
                height: 150,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: fotos.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => GestureDetector(
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => FotoGross(fotos: fotos, start: i))),
                    child: Stack(children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.file(store.fotoDatei(fotos[i]), width: 200, height: 150, fit: BoxFit.cover, cacheWidth: 600),
                      ),
                      Positioned(
                        left: 6,
                        bottom: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(6)),
                          child: Text(fotos[i].typ, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
            if (zeigeTuer) ...[
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 6, children: [
                for (final (l, v) in [('Klingel', k.klingel), ('Etage', k.etage), ('Aufzug', k.aufzug), ('Schlüssel', k.schl)])
                  if (v.isNotEmpty) Chip(label: Text('$l: $v'), visualDensity: VisualDensity.compact),
                if (k.code.isNotEmpty)
                  ActionChip(
                    avatar: const Icon(Icons.key, size: 18),
                    label: Text(codeSichtbar ? 'Code: ${k.code}' : 'Code zeigen'),
                    onPressed: () => setState(() => codeSichtbar = !codeSichtbar),
                  ),
              ]),
              if (k.hin.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(k.hin, style: TextStyle(color: cs.onSurfaceVariant), maxLines: 3, overflow: TextOverflow.ellipsis),
                ),
              const SizedBox(height: 8),
            ],
            if (phase == Phase.auto && zielIstParkplatz && nahe && k.parkNote.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  const Padding(padding: EdgeInsets.only(right: 8), child: Icon(Icons.local_parking, color: blau)),
                  Expanded(child: Text(k.parkNote, maxLines: 3, overflow: TextOverflow.ellipsis)),
                ]),
              ),
            if (widget.inTour && (phase == Phase.fuss || phase == Phase.da))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1D7A46), minimumSize: const Size(48, 58)),
                  onPressed: () => _weiter(Status.fertig),
                  icon: const Icon(Icons.check_circle),
                  label: Text(
                    naechster != null ? 'Fertig – weiter zu ${naechster.titel} (${nr + 1}/$gesamt)' : 'Fertig – Tour abschließen',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            steuerung,
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(naviQuelle(art), style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _stationGross(Foto f, int i) {
    return GestureDetector(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => FotoGross(fotos: [for (final s in stationen) s.foto], start: i))),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Stack(children: [
          Image.file(store.fotoDatei(f), height: 230, width: double.infinity, fit: BoxFit.cover, cacheWidth: 1000),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 18, 12, 10),
              decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Colors.black87])),
              child: Text(
                '${i + 1}. ${f.notiz.isNotEmpty ? f.notiz : 'Fotostelle'}',
                style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _restInfo() {
    final r = route;
    if (phase == Phase.auto && r != null) {
      final rest = math.max(0.0, r.kum.last - entlang);
      final sek = r.laenge > 0 ? r.sekunden * rest / r.laenge : 0.0;
      final an = DateTime.now().add(Duration(seconds: sek.round()));
      final stand = widget.inTour ? ' · ${touren.stand(store).$1}/${touren.stand(store).$2}' : '';
      return FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text('${an.hour.toString().padLeft(2, '0')}:${an.minute.toString().padLeft(2, '0')}',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Color(0xFF1D7A46), height: 1.1)),
          Text('${strecke(rest)} · ${dauer(sek)}$stand', style: const TextStyle(fontSize: 14)),
        ]),
      );
    }
    return Text(
      genau < 999 && genau > 25 ? 'GPS ungenau (±${genau.round()} m)' : k.titel,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      overflow: TextOverflow.ellipsis,
    );
  }

  // ------------------------------------------------------------------ Tour

  /// Der Patient nach diesem, falls die Tour weitergeht.
  Klient? _naechsterPatient() {
    // wie touren.aktueller(), nachdem dieser Patient erledigt ist
    for (final x in touren.klienten(store)) {
      if (x.id != k.id && touren.statusVon(x.id) == Status.offen) return x;
    }
    return null;
  }

  Future<void> _ueberspringen() async {
    final ja = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${k.titel} überspringen?'),
        content: const Text('Der Patient bleibt in der Tour und kann später noch angefahren werden.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Abbrechen')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Überspringen')),
        ],
      ),
    );
    if (ja == true) _weiter(Status.ausgelassen);
  }

  Future<void> _weiter(Status st) async {
    touren.setzen(k.id, st);
    final n = touren.aktueller(store);
    if (n != null) {
      await tts.stop();
      if (!mounted) return;
      Navigator.of(context).pushReplacement(PageRouteBuilder(
        pageBuilder: (_, _, _) => NavigationScreen(klient: n, inTour: true),
        transitionsBuilder: (_, a, _, c) => FadeTransition(opacity: a, child: c),
      ));
      return;
    }
    final ausgelassen = touren.status.values.where((v) => v == Status.ausgelassen).length;
    _sag('Tour geschafft. Gute Arbeit!');
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.celebration, color: orange, size: 48),
        title: const Text('Tour geschafft!'),
        content: Text(ausgelassen == 0
            ? 'Alle Patienten erledigt.'
            : '$ausgelassen ${ausgelassen == 1 ? 'Patient wurde' : 'Patienten wurden'} übersprungen.'),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
      ),
    );
    if (mounted) Navigator.pop(context);
  }
}
