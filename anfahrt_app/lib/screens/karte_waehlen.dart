import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../geo.dart';
import '../standort.dart';
import 'karte.dart';

/// Karte verschieben, bis der Pin in der Mitte auf der richtigen Stelle sitzt.
class KarteWaehlenScreen extends StatefulWidget {
  const KarteWaehlenScreen({super.key, required this.titel, this.start, this.adresse = '', required this.farbe});
  final String titel;
  final LatLng? start;
  final String adresse;
  final Color farbe;
  @override
  State<KarteWaehlenScreen> createState() => _KarteWaehlenScreenState();
}

class _KarteWaehlenScreenState extends State<KarteWaehlenScreen> {
  final map = MapController();
  final suche = TextEditingController();
  List<Treffer> treffer = [];
  bool sucht = false;
  String? meldung;
  KartenArt art = KartenArt.satellit;

  @override
  void initState() {
    super.initState();
    suche.text = widget.adresse;
    if (widget.start == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (widget.adresse.trim().isNotEmpty) {
          await _suchen(sofortSpringen: true);
        } else {
          final p = await letzterStandort();
          if (p != null && mounted) map.move(p, 17);
        }
      });
    }
  }

  @override
  void dispose() {
    suche.dispose();
    super.dispose();
  }

  Future<void> _suchen({bool sofortSpringen = false}) async {
    final q = suche.text.trim();
    if (q.isEmpty) return;
    final k = koordAusText(q);
    if (k != null) {
      map.move(k, 19);
      setState(() => treffer = []);
      return;
    }
    setState(() {
      sucht = true;
      meldung = null;
    });
    try {
      var t = await adresseSuchen(q);
      if (t.isEmpty) {
        // zweiter Versuch: aufgeräumt, anderer Suchdienst, notfalls nur Straße/Ort
        final f = await adresseFinden(q);
        if (f != null) t = [Treffer(f.ungefaehr ? '${f.name} (ungefähr)' : f.name, f.punkt)];
      }
      if (!mounted) return;
      setState(() {
        treffer = sofortSpringen && t.isNotEmpty ? [] : t;
        meldung = t.isEmpty ? 'Nichts gefunden. Versuch es mit Straße und Ort.' : null;
      });
      if (sofortSpringen && t.isNotEmpty) map.move(t.first.punkt, 18);
    } catch (e) {
      if (mounted) setState(() => meldung = 'Suche geht gerade nicht. Ist Internet an?');
    } finally {
      if (mounted) setState(() => sucht = false);
    }
  }

  Future<void> _ich() async {
    try {
      final r = await hierStehe();
      map.move(r.punkt, 19);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.titel)),
      body: ListenableBuilder(listenable: strassenServer, builder: (context, _) => _inhalt(context)),
    );
  }

  Widget _inhalt(BuildContext context) {
    final unten = MediaQuery.paddingOf(context).bottom;
    return Stack(children: [
        FlutterMap(
          mapController: map,
          options: MapOptions(
            initialCenter: widget.start ?? const LatLng(51.16, 10.45),
            initialZoom: widget.start != null ? 19 : 6,
            maxZoom: 20,
            interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
          ),
          children: kartenEbenen(art),
        ),
        // Pin in der Mitte, Spitze genau auf dem Mittelpunkt
        IgnorePointer(
          child: Center(
            child: Transform.translate(offset: const Offset(0, -22), child: Icon(Icons.location_on, size: 48, color: widget.farbe, shadows: const [Shadow(blurRadius: 4, color: Colors.black38)])),
          ),
        ),
        Positioned(
          left: 12,
          right: 12,
          top: 12,
          child: Material(
            elevation: 3,
            borderRadius: BorderRadius.circular(14),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                controller: suche,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _suchen(),
                decoration: InputDecoration(
                  hintText: 'Adresse, Koordinaten oder Google-Maps-Link',
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.all(14),
                  suffixIcon: sucht
                      ? const Padding(padding: EdgeInsets.all(14), child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)))
                      : IconButton(icon: const Icon(Icons.search), onPressed: _suchen, tooltip: 'Suchen'),
                ),
              ),
              if (meldung != null) Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 12), child: Text(meldung!)),
              for (final t in treffer.take(5))
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.place_outlined),
                  title: Text(t.name, maxLines: 2, overflow: TextOverflow.ellipsis),
                  onTap: () {
                    map.move(t.punkt, 18);
                    setState(() => treffer = []);
                    FocusScope.of(context).unfocus();
                  },
                ),
            ]),
          ),
        ),
        Positioned(
          right: 12,
          bottom: unten + 96,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            KartenArtKnopf(art: art, onWechsel: (a) => setState(() => art = a)),
            const SizedBox(height: 12),
            FloatingActionButton(heroTag: 'ich', onPressed: _ich, tooltip: 'Mein Standort', child: const Icon(Icons.my_location)),
          ]),
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: unten + 16,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Align(alignment: Alignment.centerLeft, child: KartenHinweis(art: art)),
            const SizedBox(height: 6),
            const KartenFehlerAnzeige(),
            const SizedBox(height: 6),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: widget.farbe, foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(context, map.camera.center),
              child: const Text('Diese Stelle übernehmen'),
            ),
          ]),
        ),
      ]);
  }
}
