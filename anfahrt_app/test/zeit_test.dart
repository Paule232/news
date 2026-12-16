import 'dart:convert';
import 'dart:io';

import 'package:anfahrt/main.dart';
import 'package:anfahrt/screens/zeit.dart';
import 'package:anfahrt/zeit.dart';
import 'package:anfahrt/zeit_export.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Dienst _d(String id, DateTime b, DateTime? e, {List<Pause>? p, double km = 0}) =>
    Dienst(id: id, beginn: b, ende: e, pausen: p, meter: km * 1000);

Future<ZeitStore> _beispiel() async {
  final z = await ZeitStore.ladenAus(Directory.systemTemp.createTempSync('zeit'));
  z.hinzufuegen(_d('a', DateTime(2026, 12, 1, 6, 30), DateTime(2026, 12, 1, 13, 15),
      p: [Pause(DateTime(2026, 12, 1, 10, 0), DateTime(2026, 12, 1, 10, 30))], km: 48.3));
  z.hinzufuegen(_d('b', DateTime(2026, 12, 1, 17, 0), DateTime(2026, 12, 1, 20, 10), km: 21.7));
  z.hinzufuegen(_d('c', DateTime(2026, 12, 2, 6, 45), DateTime(2026, 12, 2, 12, 50),
      p: [Pause(DateTime(2026, 12, 2, 9, 40), DateTime(2026, 12, 2, 10, 0))], km: 37.25));
  z.hinzufuegen(_d('x', DateTime(2026, 11, 30, 7, 0), DateTime(2026, 11, 30, 12, 0), km: 10));
  return z;
}

void main() {
  test('Arbeitszeit ohne Pausen, offene Pause zählt bis jetzt', () {
    final d = _d('a', DateTime(2026, 12, 1, 7), DateTime(2026, 12, 1, 13, 30), p: [
      Pause(DateTime(2026, 12, 1, 10), DateTime(2026, 12, 1, 10, 30)),
      Pause(DateTime(2026, 12, 1, 13), DateTime(2026, 12, 1, 14)), // ragt übers Ende hinaus
    ]);
    expect(d.pause().inMinutes, 60);
    expect(d.arbeit().inMinutes, 6 * 60 + 30 - 60);

    final l = _d('l', DateTime(2026, 12, 1, 7), null, p: [Pause(DateTime(2026, 12, 1, 9))]);
    expect(l.inPause, isTrue);
    expect(l.arbeit(DateTime(2026, 12, 1, 9, 20)).inMinutes, 120);
  });

  test('Kilometerzähler: Auto zählt, zu Fuß und Sprünge nicht', () {
    final k = Kilometerzaehler();
    final t0 = DateTime(2026, 12, 1, 8);
    expect(k.punkt(52.0, 13.0, t0, 5), 0);
    // ~111 m in 4 s = 100 km/h -> zählt
    expect(k.punkt(52.001, 13.0, t0.add(const Duration(seconds: 4)), 5), closeTo(111, 1));
    // ~111 m in 80 s = 5 km/h (zu Fuß) -> zählt nicht
    expect(k.punkt(52.002, 13.0, t0.add(const Duration(seconds: 84)), 5), 0);
    // nach Ampelhalt: lange Zeitspanne, aber GPS meldet Fahrt -> zählt
    expect(k.punkt(52.0015, 13.0, t0.add(const Duration(seconds: 150)), 5, tempoJetzt: 8), closeTo(55.6, 1));
    // ungenauer Punkt wird ignoriert
    expect(k.punkt(52.1, 13.0, t0.add(const Duration(seconds: 152)), 80), 0);
    // Sprung von 11 km in 10 s -> unmöglich
    expect(k.punkt(52.1015, 13.0, t0.add(const Duration(seconds: 160)), 5), 0);
  });

  test('Monat, CSV und Speichern', () async {
    final z = await _beispiel();
    expect(z.monat(2026, 12).length, 2);
    expect(z.monat(2026, 12)[DateTime(2026, 12, 1)]!.length, 2);
    final text = utf8.decode(csv(z, 2026, 12, 'Anna B.').sublist(3));
    final zeilen = text.trim().split('\n');
    expect(zeilen[1], 'Datum;Wochentag;Dienstbeginn;Pause von;Pause bis;Dienstende;Pause (Min);Arbeitszeit (h:mm);Arbeitszeit (Std);km');
    expect(zeilen[2], '01.12.2026;Di;06:30;10:00;10:30;13:15;30;6:15;6,25;48,3');
    expect(zeilen[3], '01.12.2026;Di;17:00;;;20:10;0;3:10;3,17;21,7');
    expect(zeilen.last, 'Summe;;;;;;;15:10;15,17;107,3');
    expect(dateiname('Anna B.', 2026, 12, 'pdf'), 'Arbeitszeit_2026_12_Anna_B.pdf');

    await z.fertig();
  });

  test('PDF wird erzeugt', () async {
    final z = await _beispiel();
    final b = await pdf(z, 2026, 12, 'Anna B.',
        schrift: ByteData.sublistView(File('assets/fonts/Outfit-400.ttf').readAsBytesSync()),
        schriftFett: ByteData.sublistView(File('assets/fonts/Outfit-800.ttf').readAsBytesSync()));
    expect(String.fromCharCodes(b.sublist(0, 5)), '%PDF-');
    final ziel = Platform.environment['ARRIVO_PDF'];
    if (ziel != null) File(ziel).writeAsBytesSync(b);
  });

  group('Bilder', () {
    setUpAll(() async {
      final loader = FontLoader('Outfit');
      for (final w in [400, 600, 800]) {
        loader.addFont(File('assets/fonts/Outfit-$w.ttf').readAsBytes().then((b) => ByteData.sublistView(b)));
      }
      await loader.load();
    });

    Future<void> bild(WidgetTester t, Widget w, String name) async {
      t.view.physicalSize = const Size(1080, 2340);
      t.view.devicePixelRatio = 2.7;
      await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: ThemeData(fontFamily: 'Outfit', colorSchemeSeed: blau), home: w));
      await t.pump(const Duration(milliseconds: 300));
      await expectLater(find.byWidget(w), matchesGoldenFile('bilder/$name.png'));
    }

    testWidgets('Monatsübersicht', (t) async {
      await t.runAsync(() async => arbeitszeit = await _beispiel());
      await bild(t, ZeitScreen(zeitpunkt: DateTime(2026, 12, 15)), 'zeit_monat');
    }, tags: 'bild');

    testWidgets('Dienst-Karte läuft', (t) async {
      await t.runAsync(() async {
        arbeitszeit = await ZeitStore.ladenAus(Directory.systemTemp.createTempSync('zeit'));
        arbeitszeit.hinzufuegen(_d('l', DateTime.now().subtract(const Duration(hours: 3, minutes: 12)), null, km: 34.6));
      });
      await bild(t, const Scaffold(body: Padding(padding: EdgeInsets.all(16), child: Column(children: [DienstKarte()]))), 'zeit_karte');
    }, tags: 'bild');
  });
}
