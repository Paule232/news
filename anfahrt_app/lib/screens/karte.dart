import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

const _paket = 'de.anfahrtskarte.anfahrt';

enum KartenArt { strasse, satellit }

class _Server {
  const _Server(this.name, this.url, this.hinweis, {this.sub = const [], this.maxNativ = 19});
  final String name, url, hinweis;
  final List<String> sub;
  final int maxNativ;
}

/// Straßenkarten in der Reihenfolge, in der sie probiert werden.
/// Antwortet einer nicht, wird automatisch der nächste genommen.
const _strassen = [
  _Server('OpenStreetMap', 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', '© OpenStreetMap'),
  _Server('CARTO', 'https://{s}.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}.png', '© OpenStreetMap © CARTO',
      sub: ['a', 'b', 'c', 'd'], maxNativ: 20),
];
const _satellit = _Server('Esri', 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
    'Bild: Esri, Maxar, Earthstar Geographics');
const _beschriftung = _Server('CARTO', 'https://{s}.basemaps.cartocdn.com/rastertiles/voyager_only_labels/{z}/{x}/{y}.png', '© OpenStreetMap © CARTO',
    sub: ['a', 'b', 'c', 'd'], maxNativ: 20);

/// Welcher Straßenkarten-Server gerade genutzt wird (gilt für die ganze App).
final strassenServer = ValueNotifier<int>(0);

/// Letzter Fehler beim Laden der Karte, zur Anzeige.
final kartenFehler = ValueNotifier<String?>(null);

int _fehlerInFolge = 0;

TileLayer _layer(_Server s, {bool oben = false}) => TileLayer(
      key: ValueKey(s.url),
      urlTemplate: s.url,
      subdomains: s.sub,
      userAgentPackageName: _paket,
      maxNativeZoom: s.maxNativ,
      maxZoom: 21,
      errorTileCallback: (tile, error, stack) {
        kartenFehler.value = '${s.name}: ${error.toString().split('\n').first}';
        if (oben || s == _satellit) return;
        _fehlerInFolge++;
        if (_fehlerInFolge >= 6 && strassenServer.value < _strassen.length - 1) {
          _fehlerInFolge = 0;
          // nach dem Bauen umschalten, nicht mittendrin
          WidgetsBinding.instance.addPostFrameCallback((_) => strassenServer.value++);
        }
      },
    );

/// Die Kartenebenen für FlutterMap.children.
List<Widget> kartenEbenen(KartenArt art) => art == KartenArt.satellit
    ? [_layer(_satellit), _layer(_beschriftung, oben: true)]
    : [_layer(_strassen[strassenServer.value.clamp(0, _strassen.length - 1)])];

String kartenQuelle(KartenArt art) =>
    art == KartenArt.satellit ? '${_satellit.hinweis} · ${_beschriftung.hinweis}' : _strassen[strassenServer.value.clamp(0, _strassen.length - 1)].hinweis;

/// Kleiner Quellenhinweis; zeigt außerdem an, wenn die Karte nicht lädt.
class KartenHinweis extends StatelessWidget {
  const KartenHinweis({super.key, required this.art});
  final KartenArt art;
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([kartenFehler, strassenServer]),
      builder: (context, _) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: .85), borderRadius: BorderRadius.circular(6)),
        child: Text(
          kartenQuelle(art),
          style: const TextStyle(fontSize: 11, color: Colors.black87),
        ),
      ),
    );
  }
}

/// Meldung, wenn gar keine Kartenbilder ankommen.
class KartenFehlerAnzeige extends StatelessWidget {
  const KartenFehlerAnzeige({super.key});
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String?>(
      valueListenable: kartenFehler,
      builder: (context, f, _) => f == null
          ? const SizedBox.shrink()
          : Material(
              color: const Color(0xFF8A2A12),
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => kartenFehler.value = null,
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Text('Karte lädt nicht richtig. ($f) Antippen zum Ausblenden.',
                      style: const TextStyle(color: Colors.white, fontSize: 13)),
                ),
              ),
            ),
    );
  }
}

/// Knopf zum Umschalten zwischen Straßenkarte und Satellit.
class KartenArtKnopf extends StatelessWidget {
  const KartenArtKnopf({super.key, required this.art, required this.onWechsel});
  final KartenArt art;
  final ValueChanged<KartenArt> onWechsel;
  @override
  Widget build(BuildContext context) {
    final sat = art == KartenArt.satellit;
    return FloatingActionButton.small(
      heroTag: 'kartenart',
      tooltip: sat ? 'Straßenkarte' : 'Satellit',
      onPressed: () {
        kartenFehler.value = null;
        onWechsel(sat ? KartenArt.strasse : KartenArt.satellit);
      },
      child: Icon(sat ? Icons.map : Icons.satellite_alt),
    );
  }
}

/// Fester Stil für Parkplatz- und Eingangs-Marker.
Marker zielMarker(LatLng punkt, {required Color farbe, required Widget kind}) => Marker(
      point: punkt,
      width: 40,
      height: 40,
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: farbe,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.white, width: 2.5),
          boxShadow: const [BoxShadow(blurRadius: 4, color: Colors.black26)],
        ),
        child: kind,
      ),
    );
