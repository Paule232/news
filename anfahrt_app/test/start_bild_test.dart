import 'dart:io';

import 'package:anfahrt/screens/sperre.dart';
import 'package:anfahrt/screens/start.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Rendert Bildschirme als PNG (nur mit --update-goldens), zur Sichtkontrolle.
Future<void> _bild(WidgetTester t, Widget w, String name) async {
  t.view.physicalSize = const Size(1080, 2340);
  t.view.devicePixelRatio = 2.7;
  await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: ThemeData(fontFamily: 'Outfit'), home: w));
  await t.runAsync(() async {
    for (final e in find.byType(Image).evaluate()) {
      await precacheImage((e.widget as Image).image, e);
    }
  });
  await t.pump(const Duration(milliseconds: 1000));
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

  testWidgets('Start', (t) async {
    await _bild(t, const StartScreen(), 'start');
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 3));
  }, tags: 'bild');

  testWidgets('Einrichtung', (t) async {
    await _bild(t, const EinrichtungScreen(), 'einrichtung');
  }, tags: 'bild');
}
