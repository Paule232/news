import 'dart:io';

import 'package:anfahrt/abgleich/abgleich.dart';
import 'package:anfahrt/main.dart';
import 'package:anfahrt/model.dart';
import 'package:anfahrt/screens/abgleich.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(() async {
    final loader = FontLoader('Outfit');
    for (final w in [400, 600, 800]) {
      loader.addFont(File('assets/fonts/Outfit-$w.ttf').readAsBytes().then((b) => ByteData.sublistView(b)));
    }
    await loader.load();
  });

  testWidgets('Abgleich', (t) async {
    await t.runAsync(() async {
      store = await Store.ladenAus(Directory.systemTemp.createTempSync('bild'));
    });
    abgleich = Abgleich(store);
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 2.7;
    const w = AbgleichScreen();
    await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: ThemeData(fontFamily: 'Outfit', colorSchemeSeed: blau), home: w));
    await expectLater(find.byWidget(w), matchesGoldenFile('bilder/abgleich.png'));
    await t.tap(find.text('Erstes Handy einrichten'));
    await t.pump();
    await expectLater(find.byWidget(w), matchesGoldenFile('bilder/abgleich_formular.png'));
  }, tags: 'bild');
}
