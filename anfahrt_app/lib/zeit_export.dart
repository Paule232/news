import 'dart:convert';
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'zeit.dart';

/// Eine Zeile der Monatsübersicht (ein Dienst).
class Zeile {
  Zeile(this.d);
  final Dienst d;
  String get tag => '${wochentage[d.beginn.weekday - 1]} ${datum(d.beginn)}';
  String get beginn => uhr(d.beginn);
  String get ende => d.ende == null ? 'läuft' : uhr(d.ende!);
  int get pauseMin => d.pause().inMinutes;
  Duration get arbeit => d.arbeit();
}

List<Zeile> zeilen(ZeitStore z, int jahr, int monat) =>
    [for (final e in z.monat(jahr, monat).entries) for (final d in e.value) Zeile(d)];

String dateiname(String name, int jahr, int monat, String endung) {
  final n = name.replaceAll(RegExp(r'[^A-Za-zÄÖÜäöüß0-9]+'), '_').replaceAll(RegExp(r'^_|_$'), '');
  return 'Arbeitszeit_${jahr}_${zweistellig(monat)}${n.isEmpty ? '' : '_$n'}.$endung';
}

/// CSV für Excel: Semikolon, Dezimalkomma, UTF-8 mit BOM.
Uint8List csv(ZeitStore z, int jahr, int monat, String name) {
  final l = zeilen(z, jahr, monat);
  final b = StringBuffer()
    ..writeln('Arbeitszeit ${monate[monat - 1]} $jahr;$name')
    ..writeln('Datum;Wochentag;Beginn;Ende;Pause (Min);Arbeitszeit (h:mm);Arbeitszeit (Std);km');
  var summe = Duration.zero;
  var km = 0.0;
  for (final r in l) {
    summe += r.arbeit;
    km += r.d.km;
    b.writeln([
      datum(r.d.beginn),
      wochentage[r.d.beginn.weekday - 1],
      r.beginn,
      r.ende,
      r.pauseMin,
      stunden(r.arbeit),
      dezimal(r.arbeit),
      kmText(r.d.km),
    ].join(';'));
  }
  b.writeln('Summe;;;;;${stunden(summe)};${dezimal(summe)};${kmText(km)}');
  return Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode(b.toString())]);
}

/// Monatsübersicht als PDF (A4 hoch) mit Unterschriftszeilen.
Future<Uint8List> pdf(ZeitStore z, int jahr, int monat, String name, {required ByteData schrift, required ByteData schriftFett}) async {
  final normal = pw.Font.ttf(schrift);
  final fett = pw.Font.ttf(schriftFett);
  final l = zeilen(z, jahr, monat);
  var summe = Duration.zero;
  var km = 0.0;
  for (final r in l) {
    summe += r.arbeit;
    km += r.d.km;
  }
  final tage = z.monat(jahr, monat).length;
  const blau = PdfColor.fromInt(0xFF0B2C79);
  final doc = pw.Document(title: 'Arbeitszeit ${monate[monat - 1]} $jahr', author: name, creator: 'Arrivo');

  pw.Widget zelle(String t, {bool rechts = false, bool kopf = false}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
        child: pw.Text(t,
            textAlign: rechts ? pw.TextAlign.right : pw.TextAlign.left,
            style: pw.TextStyle(font: kopf ? fett : normal, fontSize: 10, color: kopf ? PdfColors.white : PdfColors.black)),
      );

  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.fromLTRB(40, 40, 40, 36),
    theme: pw.ThemeData.withFont(base: normal, bold: fett),
    footer: (c) => pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
      pw.Text('Erstellt mit Arrivo am ${datum(DateTime.now())} · Kilometer per GPS gemessen',
          style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
      pw.Text('Seite ${c.pageNumber} von ${c.pagesCount}', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
    ]),
    build: (c) => [
      pw.Text('Arbeitszeitnachweis', style: pw.TextStyle(font: fett, fontSize: 22, color: blau)),
      pw.SizedBox(height: 4),
      pw.Text('${monate[monat - 1]} $jahr${name.isEmpty ? '' : ' · $name'}', style: const pw.TextStyle(fontSize: 13)),
      pw.SizedBox(height: 16),
      pw.Row(children: [
        for (final (t, w) in [('Arbeitszeit', '${stunden(summe)} h (${dezimal(summe)} Std)'), ('Gefahren', '${kmText(km)} km'), ('Arbeitstage', '$tage')])
          pw.Expanded(
            child: pw.Container(
              margin: const pw.EdgeInsets.only(right: 8),
              padding: const pw.EdgeInsets.all(8),
              decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey400), borderRadius: pw.BorderRadius.circular(4)),
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Text(t, style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
                pw.Text(w, style: pw.TextStyle(font: fett, fontSize: 13)),
              ]),
            ),
          ),
      ]),
      pw.SizedBox(height: 16),
      pw.Table(
        border: pw.TableBorder(horizontalInside: const pw.BorderSide(color: PdfColors.grey300, width: .5), bottom: const pw.BorderSide(color: PdfColors.grey500)),
        columnWidths: const {
          0: pw.FlexColumnWidth(2.2),
          1: pw.FlexColumnWidth(1),
          2: pw.FlexColumnWidth(1),
          3: pw.FlexColumnWidth(1),
          4: pw.FlexColumnWidth(1.3),
          5: pw.FlexColumnWidth(1),
        },
        children: [
          pw.TableRow(decoration: const pw.BoxDecoration(color: blau), repeat: true, children: [
            zelle('Datum', kopf: true),
            zelle('Beginn', kopf: true),
            zelle('Ende', kopf: true),
            zelle('Pause', kopf: true, rechts: true),
            zelle('Arbeitszeit', kopf: true, rechts: true),
            zelle('km', kopf: true, rechts: true),
          ]),
          for (final r in l)
            pw.TableRow(children: [
              zelle(r.tag),
              zelle(r.beginn),
              zelle(r.ende),
              zelle('${r.pauseMin} min', rechts: true),
              zelle('${stunden(r.arbeit)} h', rechts: true),
              zelle(kmText(r.d.km), rechts: true),
            ]),
          pw.TableRow(decoration: const pw.BoxDecoration(color: PdfColors.grey200), children: [
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
              child: pw.Text('Summe', style: pw.TextStyle(font: fett, fontSize: 10)),
            ),
            zelle(''),
            zelle(''),
            zelle(''),
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
              child: pw.Text('${stunden(summe)} h', textAlign: pw.TextAlign.right, style: pw.TextStyle(font: fett, fontSize: 10)),
            ),
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
              child: pw.Text(kmText(km), textAlign: pw.TextAlign.right, style: pw.TextStyle(font: fett, fontSize: 10)),
            ),
          ]),
        ],
      ),
      if (l.isEmpty) pw.Padding(padding: const pw.EdgeInsets.all(12), child: pw.Text('Keine Dienste in diesem Monat.')),
      pw.SizedBox(height: 48),
      pw.Row(children: [
        for (final t in ['Datum, Unterschrift Mitarbeiter/in', 'Datum, Unterschrift Vorgesetzte/r'])
          pw.Expanded(
            child: pw.Container(
              margin: const pw.EdgeInsets.only(right: 24),
              padding: const pw.EdgeInsets.only(top: 4),
              decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: PdfColors.grey700, width: .7))),
              child: pw.Text(t, style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
            ),
          ),
      ]),
    ],
  ));
  return doc.save();
}
