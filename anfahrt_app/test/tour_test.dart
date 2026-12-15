import 'dart:io';

import 'package:anfahrt/abgleich/abgleich.dart';
import 'package:anfahrt/main.dart';
import 'package:anfahrt/model.dart';
import 'package:anfahrt/screens/liste.dart';
import 'package:anfahrt/screens/tour.dart';
import 'package:anfahrt/tour.dart';
import 'package:anfahrt/zeit.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _bild(WidgetTester t, Widget w, String name) async {
  t.view.physicalSize = const Size(1080, 2340);
  t.view.devicePixelRatio = 2.7;
  await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: ThemeData(fontFamily: 'Outfit', colorSchemeSeed: blau), home: w));
  await t.runAsync(() async {
    for (final e in find.byType(Image).evaluate()) {
      await precacheImage((e.widget as Image).image, e);
    }
  });
  await t.pump(const Duration(milliseconds: 500));
  await expectLater(find.byWidget(w), matchesGoldenFile('bilder/$name.png'));
}

void main() {
  setUpAll(() async {
    final loader = FontLoader('Outfit');
    for (final w in [400, 600, 800]) {
      loader.addFont(File('assets/fonts/Outfit-$w.ttf').readAsBytes().then((b) => ByteData.sublistView(b)));
    }
    await loader.load();
  });

  test('Ort aus der Adresse', () {
    expect(ortVon('Hauptstr. 5, 12345 Musterstadt'), 'Musterstadt');
    expect(ortVon('Am Markt 1, 01234 Bad Neustadt, Deutschland'), 'Bad Neustadt');
    expect(ortVon('Lindenweg 3, Waldhausen'), 'Waldhausen');
    expect(ortVon('Lindenweg 3'), 'Ohne Ort');
  });

  testWidgets('Tourenplaner', (t) async {
    final tmp = Directory.systemTemp.createTempSync('arrivo');
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => tmp.path,
    );
    await t.runAsync(() async {
      store = await Store.laden();
      touren = await TourStore.laden();
      arbeitszeit = await ZeitStore.laden();
      abgleich = Abgleich(store);
      final daten = [
        ('MK', 'Hauptstr. 5, 12345 Musterstadt'),
        ('HB', 'Lindenweg 3, 12345 Musterstadt'),
        ('EW', 'Am Bach 12, 12346 Waldhausen'),
        ('GS', 'Kirchgasse 1, 12346 Waldhausen'),
        ('FR', 'Feldweg 7, 12345 Musterstadt'),
      ];
      for (final (i, (kz, adr)) in daten.indexed) {
        await store.speichern(Klient(id: 'k$i', kz: kz, adr: adr, neu: false));
      }
      for (final id in ['k2', 'k0', 'k4', 'k1']) {
        touren.umschalten(id);
      }
      touren.starten();
      touren.setzen('k2', Status.fertig);
    });
    await _bild(t, const TourScreen(), 'tour');
    await _bild(t, const TourAuswahlScreen(), 'tour_auswahl');
    await _bild(t, const ListeScreen(), 'liste_tour');
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  }, tags: 'bild');
}
