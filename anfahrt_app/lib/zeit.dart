import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:path_provider/path_provider.dart';

import 'standort.dart';

/// Arbeitszeit und gefahrene Kilometer. Bleibt nur auf diesem Handy
/// (wird bewusst nicht mit dem NAS abgeglichen).

class Pause {
  Pause(this.von, [this.bis]);
  DateTime von;
  DateTime? bis;

  Map<String, dynamic> toJson() => {'von': von.toIso8601String(), if (bis != null) 'bis': bis!.toIso8601String()};
  factory Pause.fromJson(Map<String, dynamic> j) => Pause(DateTime.parse(j['von'] as String), j['bis'] == null ? null : DateTime.parse(j['bis'] as String));
}

class Dienst {
  Dienst({required this.id, required this.beginn, this.ende, List<Pause>? pausen, this.meter = 0}) : pausen = pausen ?? [];
  final String id;
  DateTime beginn;
  DateTime? ende;
  final List<Pause> pausen;
  double meter;

  bool get laeuft => ende == null;
  Pause? get offenePause => pausen.isNotEmpty && pausen.last.bis == null ? pausen.last : null;
  bool get inPause => laeuft && offenePause != null;

  double get km => meter / 1000;

  /// „10:00–10:30, 12:15–12:30“ (eine offene Pause: „10:00–läuft“)
  String get pausenText => pausen.isEmpty ? 'keine' : pausen.map((p) => '${uhr(p.von)}–${p.bis == null ? 'läuft' : uhr(p.bis!)}').join(', ');

  /// Pausenzeit innerhalb des Dienstes (bis [jetzt], falls noch offen).
  Duration pause([DateTime? jetzt]) {
    final bisDienst = ende ?? jetzt ?? DateTime.now();
    var s = Duration.zero;
    for (final p in pausen) {
      final von = p.von.isBefore(beginn) ? beginn : p.von;
      var bis = p.bis ?? bisDienst;
      if (bis.isAfter(bisDienst)) bis = bisDienst;
      if (bis.isAfter(von)) s += bis.difference(von);
    }
    return s;
  }

  Duration arbeit([DateTime? jetzt]) {
    final bis = ende ?? jetzt ?? DateTime.now();
    final d = bis.difference(beginn) - pause(jetzt);
    return d.isNegative ? Duration.zero : d;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'beginn': beginn.toIso8601String(),
        if (ende != null) 'ende': ende!.toIso8601String(),
        'pausen': pausen.map((p) => p.toJson()).toList(),
        'meter': meter,
      };

  factory Dienst.fromJson(Map<String, dynamic> j) => Dienst(
        id: j['id'] as String,
        beginn: DateTime.parse(j['beginn'] as String),
        ende: j['ende'] == null ? null : DateTime.parse(j['ende'] as String),
        pausen: [for (final p in (j['pausen'] ?? []) as List) Pause.fromJson(p as Map<String, dynamic>)],
        meter: ((j['meter'] ?? 0) as num).toDouble(),
      );
}

/// Zählt gefahrene Meter aus GPS-Punkten. Zu Fuß gegangene Strecken (unter
/// etwa 11 km/h), ungenaue Punkte und unmögliche Sprünge zählen nicht.
class Kilometerzaehler {
  static const minTempo = 3.0; // m/s ≈ 11 km/h
  static const maxTempo = 70.0; // m/s ≈ 250 km/h
  static const maxUngenau = 35.0; // m

  ({double lat, double lon, DateTime zeit})? _letzter;

  void zuruecksetzen() => _letzter = null;

  /// Gibt die neu gefahrenen Meter zurück.
  /// [tempoJetzt] ist die vom GPS gemeldete Geschwindigkeit (m/s): Nach einem
  /// Halt an der Ampel zählt die Strecke dann trotz langer Zeitspanne.
  double punkt(double lat, double lon, DateTime zeit, double genauigkeit, {double tempoJetzt = 0}) {
    if (genauigkeit > maxUngenau) return 0;
    final l = _letzter;
    _letzter = (lat: lat, lon: lon, zeit: zeit);
    if (l == null) return 0;
    final sek = zeit.difference(l.zeit).inMilliseconds / 1000;
    if (sek <= 0) return 0;
    final m = abstand(l.lat, l.lon, lat, lon);
    final tempo = m / sek;
    if (tempo > maxTempo) return 0;
    if (tempo < minTempo && !(tempoJetzt >= minTempo && m < 300)) return 0;
    return m;
  }

  static double abstand(double lat1, double lon1, double lat2, double lon2) {
    const r = 6371000.0;
    double rad(double g) => g * pi / 180;
    final dLat = rad(lat2 - lat1), dLon = rad(lon2 - lon1);
    final a = sin(dLat / 2) * sin(dLat / 2) + cos(rad(lat1)) * cos(rad(lat2)) * sin(dLon / 2) * sin(dLon / 2);
    return 2 * r * asin(sqrt(a));
  }
}

class ZeitStore extends ChangeNotifier {
  ZeitStore._(this._datei);
  final File _datei;
  final List<Dienst> dienste = [];

  /// Meldung, wenn die Kilometermessung nicht läuft (z. B. ohne Standort-Erlaubnis).
  String? gpsHinweis;

  static Future<ZeitStore> laden() async {
    final dir = await getApplicationDocumentsDirectory();
    return ladenAus(dir);
  }

  static Future<ZeitStore> ladenAus(Directory dir) async {
    final z = ZeitStore._(File('${dir.path}/zeit.json'));
    if (await z._datei.exists()) {
      try {
        final j = jsonDecode(await z._datei.readAsString()) as Map<String, dynamic>;
        z.dienste.addAll([for (final d in (j['dienste'] ?? []) as List) Dienst.fromJson(d as Map<String, dynamic>)]);
        z._sortieren();
      } catch (_) {}
    }
    return z;
  }

  Dienst? get aktiv {
    for (final d in dienste.reversed) {
      if (d.laeuft) return d;
    }
    return null;
  }

  // ------------------------------------------------------------ Stempeln

  Future<void> beginnen() async {
    if (aktiv != null) return;
    final jetzt = DateTime.now();
    dienste.add(Dienst(id: jetzt.microsecondsSinceEpoch.toRadixString(36), beginn: jetzt));
    _speichern();
    await zaehlen();
  }

  void pauseUmschalten() {
    final d = aktiv;
    if (d == null) return;
    final p = d.offenePause;
    if (p != null) {
      p.bis = DateTime.now();
      _speichern();
      zaehlen();
    } else {
      d.pausen.add(Pause(DateTime.now()));
      _anhalten();
      _speichern();
    }
  }

  void beenden() {
    final d = aktiv;
    if (d == null) return;
    final jetzt = DateTime.now();
    d.offenePause?.bis = jetzt;
    d.ende = jetzt;
    _anhalten();
    _speichern();
  }

  // ------------------------------------------------------------ Korrigieren

  void hinzufuegen(Dienst d) {
    dienste.add(d);
    _sortieren();
    _speichern();
  }

  /// Nach dem Bearbeiten eines Dienstes aufrufen.
  void geaendert() {
    _sortieren();
    _speichern();
    if (aktiv == null || aktiv!.inPause) _anhalten();
  }

  void loeschen(Dienst d) {
    dienste.remove(d);
    if (aktiv == null) _anhalten();
    _speichern();
  }

  Future<void> allesLoeschen() async {
    _anhalten();
    dienste.clear();
    _speichern();
  }

  // ------------------------------------------------------------ Auswertung

  /// Dienste eines Monats, nach Tagen gruppiert (gezählt wird der Tag des Beginns).
  Map<DateTime, List<Dienst>> monat(int jahr, int monat) {
    final r = <DateTime, List<Dienst>>{};
    for (final d in dienste) {
      if (d.beginn.year == jahr && d.beginn.month == monat) {
        r.putIfAbsent(DateTime(jahr, monat, d.beginn.day), () => []).add(d);
      }
    }
    return r;
  }

  // ------------------------------------------------------------ GPS

  StreamSubscription<Position>? _gps;
  final _zaehler = Kilometerzaehler();
  DateTime _gespeichert = DateTime(0);

  bool get zaehlt => _gps != null;

  /// Startet die Kilometermessung, wenn ein Dienst läuft (auch nach einem Neustart der App).
  Future<void> zaehlen() async {
    final d = aktiv;
    if (d == null || d.inPause || _gps != null) return;
    final f = await standortErlauben();
    gpsHinweis = f;
    if (f != null) {
      notifyListeners();
      return;
    }
    _zaehler.zuruecksetzen();
    _gps = positionen(titel: 'Im Dienst', text: 'Arrivo zählt die gefahrenen Kilometer', abstand: 15).listen(
      (p) {
        final d = aktiv;
        if (d == null || d.inPause) return;
        final m = _zaehler.punkt(p.latitude, p.longitude, p.timestamp, p.accuracy, tempoJetzt: p.speed);
        if (m <= 0) return;
        d.meter += m;
        notifyListeners();
        if (DateTime.now().difference(_gespeichert) > const Duration(seconds: 30)) _speichern();
      },
      onError: (_) {},
    );
    notifyListeners();
  }

  void _anhalten() {
    _gps?.cancel();
    _gps = null;
    _zaehler.zuruecksetzen();
  }

  // ------------------------------------------------------------ Speichern

  void _sortieren() => dienste.sort((a, b) => a.beginn.compareTo(b.beginn));

  Future<void> _warteschlange = Future.value();

  void _speichern() {
    _gespeichert = DateTime.now();
    notifyListeners();
    _warteschlange = _warteschlange.then((_) => _schreiben()).catchError((_) {});
  }

  Future<void> _schreiben() async {
    final tmp = File('${_datei.path}.tmp');
    await tmp.writeAsString(jsonEncode({'dienste': dienste.map((d) => d.toJson()).toList()}));
    await tmp.rename(_datei.path);
  }

  @visibleForTesting
  Future<void> fertig() => _warteschlange;
}

// ------------------------------------------------------------ Formatierung

String zweistellig(int n) => n.toString().padLeft(2, '0');
String uhr(DateTime t) => '${zweistellig(t.hour)}:${zweistellig(t.minute)}';
String datum(DateTime t) => '${zweistellig(t.day)}.${zweistellig(t.month)}.${t.year}';

/// 5:23 h
String stunden(Duration d) => '${d.inHours}:${zweistellig(d.inMinutes % 60)}';

/// 5,38 (Dezimalstunden, für Abrechnungen)
String dezimal(Duration d) => (d.inMinutes / 60).toStringAsFixed(2).replaceAll('.', ',');

String kmText(double km) => km.toStringAsFixed(1).replaceAll('.', ',');

const wochentage = ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'];
const monate = ['Januar', 'Februar', 'März', 'April', 'Mai', 'Juni', 'Juli', 'August', 'September', 'Oktober', 'November', 'Dezember'];
