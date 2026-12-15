import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';


/// Kartenkacheln von OpenStreetMap (für private, geringe Nutzung erlaubt).
final osmKacheln = TileLayer(
  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
  userAgentPackageName: 'de.anfahrtskarte.anfahrt',
  maxNativeZoom: 19,
  maxZoom: 20,
);

const osmHinweis = _OsmHinweis();

class _OsmHinweis extends StatelessWidget {
  const _OsmHinweis();
  @override
  Widget build(BuildContext context) {
    return SimpleAttributionWidget(
      source: const Text('OpenStreetMap', style: TextStyle(color: Colors.black87)),
      onTap: () => launchUrl(Uri.parse('https://www.openstreetmap.org/copyright'), mode: LaunchMode.externalApplication),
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
