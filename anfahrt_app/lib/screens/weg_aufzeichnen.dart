import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../geo.dart';
import '../main.dart';
import '../model.dart';
import '../standort.dart';
import 'karte.dart';

/// Was die Aufzeichnung zurückgibt.
class WegErgebnis {
  WegErgebnis({required this.pfad, required this.stationen, this.park, this.ein, this.einFoto});
  final List<LatLng> pfad;
  final List<Foto> stationen;
  final LatLng? park; // nur gesetzt, wenn vorher noch kein Parkplatz da war
  final LatLng? ein;
  final Foto? einFoto;
}

const _vorschlaege = ['Hier links', 'Hier rechts', 'Geradeaus weiter', 'Durch das Tor', 'In den Hof', 'Treppe hoch', 'Hintereingang'];

/// Fußweg vom Parkplatz zur Tür aufzeichnen, mit Fotostellen unterwegs.
class WegAufzeichnenScreen extends StatefulWidget {
  const WegAufzeichnenScreen({super.key, required this.titel, this.park});
  final String titel;
  final LatLng? park;
  @override
  State<WegAufzeichnenScreen> createState() => _WegAufzeichnenScreenState();
}

class _WegAufzeichnenScreenState extends State<WegAufzeichnenScreen> {
  final map = MapController();
  StreamSubscription<Position>? _sub;
  final pfad = <LatLng>[];
  final stationen = <Foto>[];
  LatLng? pos;
  double genau = 999;
  bool kartBereit = false;
  bool kamera = false; // Kamera gerade offen
  bool fertig = false;
  String? fehler;
  KartenArt art = KartenArt.satellit;

  double get strecke_ {
    var m = 0.0;
    for (var i = 1; i < pfad.length; i++) {
      m += meter(pfad[i - 1], pfad[i]);
    }
    return m;
  }

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable();
    _start();
  }

  @override
  void dispose() {
    _sub?.cancel();
    WakelockPlus.disable();
    if (!fertig) {
      // abgebrochen: aufgenommene Fotos wieder löschen
      for (final f in stationen) {
        store.fotoDatei(f).delete().then((_) {}, onError: (_) {});
      }
    }
    super.dispose();
  }

  Future<void> _start() async {
    final f = await standortErlauben();
    if (f != null) {
      setState(() => fehler = f);
      return;
    }
    _sub = positionen(titel: 'Weg wird aufgezeichnet', text: 'Anfahrtskarte zeichnet den Weg zu ${widget.titel} auf').listen(
      (p) {
        final neu = LatLng(p.latitude, p.longitude);
        setState(() {
          pos = neu;
          genau = p.accuracy;
          // nur brauchbare Punkte, und nicht bei jedem Zittern
          if (p.accuracy <= 25 && (pfad.isEmpty || meter(pfad.last, neu) >= 3)) {
            pfad.add(neu);
          }
        });
        if (kartBereit) map.move(neu, map.camera.zoom < 17 ? 19 : map.camera.zoom);
      },
      onError: (_) => setState(() => fehler = 'Kein GPS-Signal.'),
    );
  }

  LatLng? get _hier => pos;

  Future<Foto?> _foto(String typ) async {
    final hier = _hier;
    setState(() => kamera = true);
    final x = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 1800, maxHeight: 1800, imageQuality: 80);
    if (mounted) setState(() => kamera = false);
    if (x == null) return null;
    return store.fotoUebernehmen(x.path, typ, punkt: pos ?? hier);
  }

  Future<void> _fotostelle() async {
    if (pos == null) return;
    final f = await _foto('Weg');
    if (f == null || !mounted) return;
    // Punkt der Fotostelle auch in den Weg aufnehmen
    if (pfad.isEmpty || meter(pfad.last, f.punkt!) >= 1) pfad.add(f.punkt!);
    final notiz = await _notizFragen(f);
    if (!mounted) return;
    setState(() {
      f.notiz = notiz ?? '';
      stationen.add(f);
    });
  }

  Future<String?> _notizFragen(Foto f) {
    final c = TextEditingController();
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(ctx).bottom + MediaQuery.paddingOf(ctx).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.file(store.fotoDatei(f), width: 72, height: 72, fit: BoxFit.cover, cacheWidth: 216),
            ),
            const SizedBox(width: 12),
            const Expanded(child: Text('Was soll man hier wissen?', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
          ]),
          const SizedBox(height: 12),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final v in _vorschlaege) ActionChip(label: Text(v), onPressed: () => c.text = c.text.isEmpty ? v : '${c.text}, ${v.toLowerCase()}'),
          ]),
          const SizedBox(height: 10),
          TextField(
            controller: c,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(hintText: 'z. B. Hier links durch das Tor (optional)'),
          ),
          const SizedBox(height: 12),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Fotostelle speichern')),
        ]),
      ),
    );
  }

  Future<void> _angekommen() async {
    if (pos == null) return;
    final tuer = pos!;
    final f = await _foto('Eingang');
    if (!mounted) return;
    if (pfad.isEmpty || meter(pfad.last, tuer) >= 1) pfad.add(tuer);
    fertig = true;
    Navigator.pop(
      context,
      WegErgebnis(
        pfad: List.of(pfad),
        stationen: List.of(stationen),
        park: widget.park == null && pfad.isNotEmpty ? pfad.first : null,
        ein: tuer,
        einFoto: f,
      ),
    );
  }

  Future<bool> _abbrechenOk() async {
    if (pfad.length < 2 && stationen.isEmpty) return true;
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Aufzeichnung verwerfen?'),
        content: const Text('Der bisher gegangene Weg und die Fotostellen werden nicht gespeichert.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Weiter aufzeichnen')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Verwerfen')),
        ],
      ),
    );
    return r == true;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final weitWeg = widget.park != null && pfad.isNotEmpty && meter(widget.park!, pfad.first) > 60;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _abbrechenOk() && context.mounted) Navigator.pop(context);
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Weg aufzeichnen')),
        body: ListenableBuilder(
          listenable: strassenServer,
          builder: (context, _) => Stack(children: [
            FlutterMap(
              mapController: map,
              options: MapOptions(
                initialCenter: widget.park ?? const LatLng(51.16, 10.45),
                initialZoom: widget.park != null ? 19 : 6,
                maxZoom: 21,
                onMapReady: () => kartBereit = true,
              ),
              children: [
                ...kartenEbenen(art),
                if (pfad.length > 1)
                  PolylineLayer(polylines: [
                    Polyline(points: pfad, strokeWidth: 5, color: orange, borderStrokeWidth: 2, borderColor: Colors.white),
                  ]),
                MarkerLayer(markers: [
                  if (widget.park != null)
                    zielMarker(widget.park!, farbe: blau, kind: const Text('P', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 20))),
                  for (final (i, s) in stationen.indexed)
                    zielMarker(s.punkt!, farbe: orange, kind: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900))),
                  if (pos != null)
                    Marker(
                      point: pos!,
                      width: 26,
                      height: 26,
                      child: Container(
                        decoration: BoxDecoration(color: blau, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 4)),
                      ),
                    ),
                ]),
              ],
            ),
            Positioned(
              left: 10,
              right: 10,
              top: 10,
              child: Material(
                elevation: 3,
                color: const Color(0xFF16202C),
                borderRadius: BorderRadius.circular(14),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(
                      fehler ??
                          (pos == null
                              ? 'Warte auf GPS …'
                              : 'Geh jetzt zur Haustür. Bisher ${strecke(strecke_)}${stationen.isNotEmpty ? ', ${stationen.length} Fotostellen' : ''}.'),
                      style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700),
                    ),
                    if (fehler == null)
                      Text(
                        genau > 25 && genau < 999
                            ? 'GPS noch ungenau (±${genau.round()} m), kurz warten.'
                            : 'An Abzweigungen, Toren oder Treppen auf „Foto hier“ tippen.',
                        style: const TextStyle(color: Colors.white70, fontSize: 14),
                      ),
                    if (weitWeg)
                      const Padding(
                        padding: EdgeInsets.only(top: 4),
                        child: Text('Hinweis: Du bist nicht am gespeicherten Parkplatz. Der Weg beginnt dort, wo du gestartet bist.',
                            style: TextStyle(color: Color(0xFFFFC9A8), fontSize: 13)),
                      ),
                    if (widget.park == null && pos != null)
                      const Padding(
                        padding: EdgeInsets.only(top: 4),
                        child: Text('Der Startpunkt wird als Parkplatz gespeichert.', style: TextStyle(color: Color(0xFFFFC9A8), fontSize: 13)),
                      ),
                  ]),
                ),
              ),
            ),
            Positioned(
              right: 12,
              bottom: 190 + MediaQuery.paddingOf(context).bottom,
              child: KartenArtKnopf(art: art, onWechsel: (a) => setState(() => art = a)),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: Material(
                elevation: 8,
                color: cs.surface,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      if (stationen.isNotEmpty)
                        SizedBox(
                          height: 64,
                          child: ListView(scrollDirection: Axis.horizontal, children: [
                            for (final (i, s) in stationen.indexed)
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: Stack(children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: Image.file(store.fotoDatei(s), width: 64, height: 64, fit: BoxFit.cover, cacheWidth: 192),
                                  ),
                                  Positioned(
                                    left: 3,
                                    top: 3,
                                    child: CircleAvatar(radius: 11, backgroundColor: orange, child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontSize: 12))),
                                  ),
                                  Positioned(
                                    right: 0,
                                    bottom: 0,
                                    child: GestureDetector(
                                      onTap: () => setState(() {
                                        stationen.removeAt(i);
                                        store.fotoDatei(s).delete().then((_) {}, onError: (_) {});
                                      }),
                                      child: const CircleAvatar(radius: 12, backgroundColor: Colors.black54, child: Icon(Icons.close, size: 15, color: Colors.white)),
                                    ),
                                  ),
                                ]),
                              ),
                          ]),
                        ),
                      if (stationen.isNotEmpty) const SizedBox(height: 10),
                      Row(children: [
                        Expanded(
                          child: FilledButton.tonalIcon(
                            onPressed: pos == null || kamera ? null : _fotostelle,
                            icon: const Icon(Icons.add_a_photo),
                            label: const Text('Foto hier'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(backgroundColor: orange, foregroundColor: Colors.white),
                            onPressed: pos == null || kamera ? null : _angekommen,
                            icon: const Icon(Icons.door_front_door),
                            label: const Text('An der Tür'),
                          ),
                        ),
                      ]),
                      const SizedBox(height: 4),
                      Text('„An der Tür“ setzt den Eingang und macht ein Foto der Tür.',
                          textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                      const SizedBox(height: 2),
                      Align(alignment: Alignment.centerLeft, child: KartenHinweis(art: art)),
                    ]),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
