import 'dart:io';

import 'package:anfahrt/main.dart';
import 'package:anfahrt/model.dart';
import 'package:anfahrt/screens/detail.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(() async {
    final loader = FontLoader('Outfit');
    for (final w in [400, 600, 800]) {
      loader.addFont(File('assets/fonts/Outfit-$w.ttf').readAsBytes().then((b) => ByteData.sublistView(b)));
    }
    await loader.load();
  });

  testWidgets('Detail mit Foto-Knöpfen', (t) async {
    await t.runAsync(() async {
      store = await Store.ladenAus(Directory.systemTemp.createTempSync('bild'));
      await store.speichern(Klient(
        id: 'a',
        anrede: 'Herr',
        name: 'Muster',
        kz: 'MUS',
        adr: 'Hauptstraße 5, 12345 Musterstadt',
        neu: false,
        park: const LatLng(51.0, 9.0),
        ein: const LatLng(51.0002, 9.0001),
        pfad: const [LatLng(51.0, 9.0), LatLng(51.0002, 9.0001)],
      ));
    });
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 2.7;
    await t.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(fontFamily: 'Outfit', colorSchemeSeed: blau, brightness: Brightness.dark),
      home: const DetailScreen(id: 'a'),
    ));
    await t.pump(const Duration(milliseconds: 300));
    await expectLater(find.byType(DetailScreen), matchesGoldenFile('bilder/detail_fotos.png'));
  }, tags: 'bild');
}
