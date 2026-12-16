import 'package:latlong2/latlong.dart';
import 'package:anfahrt/model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Alte Einträge: Anrede wird vom Namen getrennt', () {
    final a = Klient.fromJson({'id': '1', 'kz': 'M-14', 'name': 'Frau M.'});
    expect((a.anrede, a.name, a.titel), ('Frau', 'M.', 'Frau M.'));
    final b = Klient.fromJson({'id': '2', 'kz': 'Herr', 'name': 'Herr'});
    expect((b.anrede, b.name, b.titel), ('Herr', '', 'Herr'));
    final c = Klient.fromJson({'id': '3', 'kz': 'HM', 'anrede': 'Herr', 'name': 'Müller'});
    expect(c.titel, 'Herr Müller');
    expect(Klient.fromJson(c.toJson()).titel, 'Herr Müller');
  });

  test('Fotos ordnen und Fotostellen einfügen', () {
    final k = Klient(id: 'x', pfad: const [LatLng(51.0, 9.0), LatLng(51.001, 9.0)], fotos: [
      Foto('p1', 'Parkplatz'),
      Foto('w1', 'Weg', punkt: const LatLng(51.0002, 9.0)),
      Foto('e1', 'Eingang'),
      Foto('w2', 'Weg', punkt: const LatLng(51.0008, 9.0)),
    ]);
    // Neue Fotostelle zwischen w1 und w2 kommt an die passende Stelle
    k.fotoEinfuegen(Foto('w3', 'Weg', punkt: const LatLng(51.0005, 9.0)));
    expect(k.fotosVom(['Weg']).map((f) => f.datei), ['w1', 'w3', 'w2']);
    // Foto ohne Standort hinten an die Weg-Fotos
    k.fotoEinfuegen(Foto('w4', 'Weg'));
    expect(k.fotosVom(['Weg']).map((f) => f.datei), ['w1', 'w3', 'w2', 'w4']);
    // Umsortieren lässt die anderen Arten an ihrem Platz
    final weg = k.fotosVom(['Weg']).toList();
    k.fotosOrdnen(['Weg'], [weg[3], weg[0], weg[2], weg[1]]);
    expect(k.fotos.map((f) => f.datei), ['p1', 'w4', 'e1', 'w1', 'w2', 'w3']);
    expect(k.stationen.map((f) => f.datei), ['w1', 'w2', 'w3']);
  });
}
