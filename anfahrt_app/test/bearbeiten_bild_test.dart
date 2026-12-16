import 'dart:io';

import 'package:anfahrt/main.dart';
import 'package:anfahrt/model.dart';
import 'package:anfahrt/screens/bearbeiten.dart';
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

  for (final (name, punkt) in [('bearbeiten_adresse', null), ('bearbeiten_adresse_ok', const LatLng(51.3, 9.47))]) {
    testWidgets(name, (t) async {
      final tmp = Directory.systemTemp.createTempSync('bild');
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => tmp.path);
      await t.runAsync(() async {
        store = await Store.ladenAus(Directory.systemTemp.createTempSync('bild'));
        await store.speichern(Klient(id: 'a', name: 'Muster', adr: 'Lindenweg 3, 12345 Musterstadt', neu: false));
      });
      t.view.physicalSize = const Size(1080, 2340);
      t.view.devicePixelRatio = 2.7;
      final k = Klient(id: 'b', anrede: 'Herr', name: 'Lidl', adr: 'Hauptstr. 5a, 12345 Musterstadt', adrPunkt: punkt);
      await t.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(fontFamily: 'Outfit', colorSchemeSeed: blau),
        home: BearbeitenScreen(original: k),
      ));
      await t.pump(const Duration(milliseconds: 300));
      await expectLater(find.byType(BearbeitenScreen), matchesGoldenFile('bilder/$name.png'));
    }, tags: 'bild');
  }
}
