import 'dart:convert';
import 'dart:io';

import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'geo.dart' show ausPfad, aufRoute;

/// Was ein Foto zeigt.
const fotoTypen = ['Hausansicht', 'Eingang', 'Weg', 'Klingel', 'Parkplatz', 'Sonstiges'];

class Foto {
  Foto(this.datei, this.typ, {this.punkt, this.notiz = ''});
  final String datei; // Dateiname im Fotos-Ordner der App
  String typ;
  LatLng? punkt; // wo das Foto aufgenommen wurde, falls bekannt
  String notiz; // z. B. "Hier links durch das Tor"

  /// Fotostelle auf dem aufgezeichneten Weg?
  bool get istStation => typ == 'Weg' && punkt != null;

  Map<String, dynamic> toJson() => {
        'datei': datei,
        'typ': typ,
        if (punkt != null) 'punkt': {'lat': punkt!.latitude, 'lng': punkt!.longitude},
        if (notiz.isNotEmpty) 'notiz': notiz,
      };
  factory Foto.fromJson(Map<String, dynamic> j) => Foto(
        j['datei'] as String,
        (j['typ'] ?? 'Sonstiges') as String,
        punkt: j['punkt'] == null ? null : LatLng((j['punkt']['lat'] as num).toDouble(), (j['punkt']['lng'] as num).toDouble()),
        notiz: (j['notiz'] ?? '') as String,
      );
}

class Klient {
  Klient({
    required this.id,
    this.kz = '',
    this.anrede = '',
    this.name = '',
    this.adr = '',
    this.neu = true,
    this.park,
    this.ein,
    this.adrPunkt,
    this.parkNote = '',
    this.weg = '',
    this.klingel = '',
    this.etage = '',
    this.aufzug = '',
    this.schl = '',
    this.code = '',
    this.hin = '',
    List<Foto>? fotos,
    List<LatLng>? pfad,
    DateTime? geaendert,
  })  : fotos = fotos ?? [],
        pfad = pfad ?? [],
        geaendert = geaendert ?? DateTime.now();

  final String id;
  String kz, anrede, name, adr; // name = Nachname
  bool neu;
  LatLng? park, ein;
  LatLng? adrPunkt; // geprüfter Ort der Adresse (Haus), für den Erstbesuch
  String parkNote, weg, klingel, etage, aufzug, schl, code, hin;
  List<Foto> fotos;
  List<LatLng> pfad; // aufgezeichneter Fußweg vom Parkplatz zur Tür
  DateTime geaendert;

  /// Fotostellen des aufgezeichneten Wegs, in Aufnahme-Reihenfolge.
  List<Foto> get stationen => fotos.where((f) => f.istStation).toList();

  double get pfadLaenge {
    var m = 0.0;
    for (var i = 1; i < pfad.length; i++) {
      m += const Distance().as(LengthUnit.Meter, pfad[i - 1], pfad[i]);
    }
    return m;
  }

  /// „Frau Müller“, sonst das Kürzel.
  String get titel => name.isNotEmpty ? '$anrede $name'.trim() : kz;

  /// Ziel für die Autofahrt: Parkplatz, sonst Eingang.
  LatLng? get fahrZiel => park ?? ein;

  List<String> get fehlt => [
        if (park == null) 'Parkplatz',
        if (ein == null) 'Eingang',
        if (fotos.isEmpty) 'Fotos',
      ];

  Iterable<Foto> fotosVom(List<String> typen) => fotos.where((f) => typen.contains(f.typ));

  /// Neue Reihenfolge für die Fotos bestimmter Arten; die übrigen bleiben, wo sie sind.
  void fotosOrdnen(List<String> typen, List<Foto> neu) {
    final plaetze = [for (var i = 0; i < fotos.length; i++) if (typen.contains(fotos[i].typ)) i];
    assert(plaetze.length == neu.length);
    for (var j = 0; j < plaetze.length && j < neu.length; j++) {
      fotos[plaetze[j]] = neu[j];
    }
  }

  /// Fügt ein Foto passend ein: Fotostellen nach ihrer Lage auf dem
  /// aufgezeichneten Weg, sonst hinter die letzten Fotos derselben Art.
  void fotoEinfuegen(Foto f) {
    var ziel = fotos.lastIndexWhere((x) => x.typ == f.typ) + 1;
    if (ziel == 0) ziel = fotos.length;
    if (f.istStation && pfad.length >= 2) {
      final r = ausPfad(pfad);
      final bei = aufRoute(r, f.punkt!, 0).entlang;
      final danach = fotos.indexWhere((x) => x.istStation && aufRoute(r, x.punkt!, 0).entlang > bei);
      if (danach >= 0) ziel = danach;
    }
    fotos.insert(ziel, f);
  }

  /// Erstes Foto einer Art, z. B. 'Parkplatz' oder 'Eingang'.
  Foto? fotoVom(String typ) => fotosVom([typ]).firstOrNull;

  Klient kopie() => Klient.fromJson(jsonDecode(jsonEncode(toJson())) as Map<String, dynamic>);

  static Map<String, double>? _p(LatLng? p) => p == null ? null : {'lat': p.latitude, 'lng': p.longitude};
  static LatLng? _l(dynamic j) => j == null ? null : LatLng((j['lat'] as num).toDouble(), (j['lng'] as num).toDouble());

  Map<String, dynamic> toJson() => {
        'id': id,
        'kz': kz,
        'anrede': anrede,
        'name': name,
        'adr': adr,
        'neu': neu,
        'park': _p(park),
        'ein': _p(ein),
        if (adrPunkt != null) 'adrPunkt': _p(adrPunkt),
        'parkNote': parkNote,
        'weg': weg,
        'klingel': klingel,
        'etage': etage,
        'aufzug': aufzug,
        'schl': schl,
        'code': code,
        'hin': hin,
        'fotos': fotos.map((f) => f.toJson()).toList(),
        'pfad': [for (final p in pfad) [p.latitude, p.longitude]],
        'geaendert': geaendert.toIso8601String(),
      };

  /// Ältere Einträge hatten Anrede und Name in einem Feld („Frau M.“).
  static (String, String) _anredeTrennen(Map<String, dynamic> j) {
    final name = ((j['name'] ?? '') as String).trim();
    if (j['anrede'] != null) return (j['anrede'] as String, name);
    final m = RegExp(r'^(Frau|Herr)\b\s*(.*)$').firstMatch(name);
    return m == null ? ('', name) : (m.group(1)!, m.group(2)!);
  }

  factory Klient.fromJson(Map<String, dynamic> j) => Klient(
        id: j['id'] as String,
        kz: (j['kz'] ?? '') as String,
        anrede: _anredeTrennen(j).$1,
        name: _anredeTrennen(j).$2,
        adr: (j['adr'] ?? '') as String,
        neu: (j['neu'] ?? false) as bool,
        park: _l(j['park']),
        ein: _l(j['ein']),
        adrPunkt: _l(j['adrPunkt']),
        parkNote: (j['parkNote'] ?? '') as String,
        weg: (j['weg'] ?? '') as String,
        klingel: (j['klingel'] ?? '') as String,
        etage: (j['etage'] ?? '') as String,
        aufzug: (j['aufzug'] ?? '') as String,
        schl: (j['schl'] ?? '') as String,
        code: (j['code'] ?? '') as String,
        hin: (j['hin'] ?? '') as String,
        fotos: ((j['fotos'] ?? []) as List).map((f) => Foto.fromJson(f as Map<String, dynamic>)).toList(),
        pfad: [for (final p in (j['pfad'] ?? []) as List) LatLng(((p as List)[0] as num).toDouble(), (p[1] as num).toDouble())],
        geaendert: DateTime.tryParse((j['geaendert'] ?? '') as String),
      );
}

/// Speichert alle Klienten als JSON-Datei und die Fotos in einem Ordner,
/// beides nur im privaten Speicher der App auf diesem Handy.
class Store extends ChangeNotifier {
  Store._(this._dir);
  final Directory _dir;
  final List<Klient> klienten = [];

  /// Gelöschte Klienten (id → Zeitpunkt), damit der Abgleich die Löschung weitergibt.
  final Map<String, int> geloescht = {};

  /// Wird nach jeder Änderung auf diesem Handy aufgerufen (für den Abgleich).
  VoidCallback? beiAenderung;

  static Future<Store> laden() async => ladenAus(await getApplicationDocumentsDirectory());

  static Future<Store> ladenAus(Directory dir) async {
    final s = Store._(dir);
    await Directory('${dir.path}/fotos').create(recursive: true);
    final f = File('${dir.path}/klienten.json');
    if (await f.exists()) {
      try {
        final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        s.klienten.addAll(((j['klienten'] ?? []) as List).map((k) => Klient.fromJson(k as Map<String, dynamic>)));
        ((j['geloescht'] ?? {}) as Map).forEach((k, v) => s.geloescht[k as String] = (v as num).toInt());
      } catch (_) {
        // Defekte Datei nicht überschreiben, sondern beiseitelegen.
        await f.copy('${dir.path}/klienten_defekt_${DateTime.now().millisecondsSinceEpoch}.json');
      }
    }
    return s;
  }

  String fotoPfad(Foto f) => '${_dir.path}/fotos/${f.datei}';
  File fotoDatei(Foto f) => File(fotoPfad(f));

  /// Kopiert ein aufgenommenes Bild in den Fotos-Ordner der App.
  Future<Foto> fotoUebernehmen(String quelle, String typ, {LatLng? punkt}) async {
    final name = 'f${DateTime.now().microsecondsSinceEpoch}.jpg';
    await File(quelle).copy('${_dir.path}/fotos/$name');
    return Foto(name, typ, punkt: punkt);
  }

  Klient? finde(String id) {
    for (final k in klienten) {
      if (k.id == id) return k;
    }
    return null;
  }

  Future<void> speichern(Klient k) async {
    k.geaendert = DateTime.now();
    final i = klienten.indexWhere((x) => x.id == k.id);
    if (i >= 0) {
      final alt = klienten[i];
      klienten[i] = k;
      await _aufraeumen(alt, k);
    } else {
      klienten.insert(0, k);
    }
    geloescht.remove(k.id);
    await _schreiben();
    beiAenderung?.call();
  }

  Future<void> entfernen(Klient k) async {
    klienten.removeWhere((x) => x.id == k.id);
    geloescht[k.id] = DateTime.now().millisecondsSinceEpoch;
    await _schreiben();
    beiAenderung?.call();
  }

  // ---- für den Abgleich: Änderungen von anderen Handys übernehmen

  bool fotoDa(String datei) => File('${_dir.path}/fotos/$datei').existsSync();

  Future<void> fotoSchreiben(String datei, List<int> daten) async {
    final f = File('${_dir.path}/fotos/$datei');
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsBytes(daten, flush: true);
    await tmp.rename(f.path);
  }

  /// Klient vom NAS übernehmen, ohne das Änderungsdatum zu verändern.
  Future<void> uebernehmen(Klient k) async {
    final i = klienten.indexWhere((x) => x.id == k.id);
    if (i >= 0) {
      final alt = klienten[i];
      klienten[i] = k;
      await _aufraeumen(alt, k);
    } else {
      klienten.insert(0, k);
    }
    geloescht.remove(k.id);
    await _schreiben();
  }

  /// Auf einem anderen Handy gelöscht.
  Future<void> fernEntfernen(String id, int zeit) async {
    final k = finde(id);
    if (k != null) {
      klienten.remove(k);
      await fotosLoeschen(k);
    }
    geloescht[id] = zeit;
    await _schreiben();
  }

  /// Fotos endgültig löschen (nach Ablauf von "Rückgängig").
  Future<void> fotosLoeschen(Klient k) async {
    for (final f in k.fotos) {
      try {
        await fotoDatei(f).delete();
      } catch (_) {}
    }
  }

  Future<void> wiederherstellen(Klient k, int index) async {
    klienten.insert(index.clamp(0, klienten.length), k);
    geloescht.remove(k.id);
    await _schreiben();
    beiAenderung?.call();
  }

  /// Alle Klienten und Fotos löschen (App zurücksetzen).
  Future<void> allesLoeschen() async {
    klienten.clear();
    geloescht.clear();
    try {
      await Directory('${_dir.path}/fotos').delete(recursive: true);
    } catch (_) {}
    await Directory('${_dir.path}/fotos').create(recursive: true);
    await _schreiben();
  }

  Future<void> _aufraeumen(Klient alt, Klient neu) async {
    final bleibt = neu.fotos.map((f) => f.datei).toSet();
    for (final f in alt.fotos) {
      if (!bleibt.contains(f.datei)) {
        try {
          await fotoDatei(f).delete();
        } catch (_) {}
      }
    }
  }

  Future<void> _warteschlange = Future.value();

  /// Schreibt nacheinander, damit sich Abgleich und Bearbeiten nicht überholen.
  Future<void> _schreiben() {
    final fertig = _warteschlange.then((_) => _schreibenJetzt());
    _warteschlange = fertig.catchError((_) {});
    return fertig;
  }

  Future<void> _schreibenJetzt() async {
    final f = File('${_dir.path}/klienten.json');
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(jsonEncode({'version': 1, 'klienten': klienten.map((k) => k.toJson()).toList(), 'geloescht': geloescht}));
    await tmp.rename(f.path);
    notifyListeners();
  }
}
