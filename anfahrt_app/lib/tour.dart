import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'model.dart';

enum Status { offen, fertig, ausgelassen }

/// Eine gespeicherte Stammtour, z. B. „Frühdienst Mo–Fr“.
class Vorlage {
  Vorlage(this.name, this.ids);
  String name;
  List<String> ids;
  Map<String, dynamic> toJson() => {'name': name, 'ids': ids};
  factory Vorlage.fromJson(Map<String, dynamic> j) => Vorlage(j['name'] as String, [for (final i in j['ids'] as List) i as String]);
}

/// Ort aus der Adresse, z. B. „Hauptstr. 5, 12345 Musterstadt“ → „Musterstadt“.
String ortVon(String adr) {
  final m = RegExp(r'\b\d{5}\s+([^,\n]+)').firstMatch(adr);
  if (m != null) return m.group(1)!.trim();
  final teile = adr.split(',').map((t) => t.trim()).where((t) => t.isNotEmpty).toList();
  if (teile.length >= 2) return teile.last.replaceAll(RegExp(r'^\d+\s*'), '');
  return 'Ohne Ort';
}

/// Die geplante Tour und die Stammtouren, nur lokal auf dem Handy.
class TourStore extends ChangeNotifier {
  TourStore._(this._datei);
  final File _datei;

  final List<String> ids = []; // Reihenfolge der Tour
  final Map<String, Status> status = {};
  bool laeuft = false;
  final List<Vorlage> vorlagen = [];

  static Future<TourStore> laden() async {
    final dir = await getApplicationDocumentsDirectory();
    final t = TourStore._(File('${dir.path}/tour.json'));
    if (await t._datei.exists()) {
      try {
        final j = jsonDecode(await t._datei.readAsString()) as Map<String, dynamic>;
        t.ids.addAll([for (final i in (j['ids'] ?? []) as List) i as String]);
        ((j['status'] ?? {}) as Map).forEach((k, v) => t.status[k as String] = Status.values.byName(v as String));
        t.laeuft = (j['laeuft'] ?? false) as bool;
        t.vorlagen.addAll([for (final v in (j['vorlagen'] ?? []) as List) Vorlage.fromJson(v as Map<String, dynamic>)]);
      } catch (_) {}
    }
    return t;
  }

  /// Nur Patienten, die es (noch) gibt.
  List<Klient> klienten(Store s) => [for (final i in ids) ?s.finde(i)];

  Status statusVon(String id) => status[id] ?? Status.offen;

  /// Der Patient, zu dem es als Nächstes geht.
  Klient? aktueller(Store s) {
    for (final k in klienten(s)) {
      if (statusVon(k.id) == Status.offen) return k;
    }
    return null;
  }

  /// Position in der Tour (1-basiert) und Gesamtzahl.
  (int, int) stand(Store s) {
    final l = klienten(s);
    final a = aktueller(s);
    return (a == null ? l.length : l.indexOf(a) + 1, l.length);
  }

  int get erledigt => status.values.where((v) => v != Status.offen).length;

  bool enthaelt(String id) => ids.contains(id);

  void umschalten(String id) {
    if (!ids.remove(id)) {
      ids.add(id);
    } else {
      status.remove(id);
    }
    _speichern();
  }

  void entfernen(String id) {
    ids.remove(id);
    status.remove(id);
    _speichern();
  }

  void einfuegen(int index, String id) {
    ids.insert(index.clamp(0, ids.length), id);
    _speichern();
  }

  /// Neue Reihenfolge übernehmen; Einträge gelöschter Patienten fallen weg.
  void reihenfolge(List<String> neu) {
    ids
      ..clear()
      ..addAll(neu);
    _speichern();
  }

  void leeren() {
    ids.clear();
    status.clear();
    laeuft = false;
    _speichern();
  }

  void starten() {
    status.clear();
    laeuft = true;
    _speichern();
  }

  void setzen(String id, Status st) {
    status[id] = st;
    _speichern();
  }

  void beenden() {
    laeuft = false;
    status.clear();
    _speichern();
  }

  void vorlageSpeichern(String name) {
    final v = vorlagen.where((v) => v.name == name).firstOrNull;
    if (v != null) {
      v.ids = [...ids];
    } else {
      vorlagen.add(Vorlage(name, [...ids]));
    }
    _speichern();
  }

  void vorlageLaden(Vorlage v, Store s) {
    ids
      ..clear()
      ..addAll(v.ids.where((i) => s.finde(i) != null));
    status.clear();
    laeuft = false;
    _speichern();
  }

  void vorlageLoeschen(Vorlage v) {
    vorlagen.remove(v);
    _speichern();
  }

  void allesLoeschen() {
    ids.clear();
    status.clear();
    vorlagen.clear();
    laeuft = false;
    _speichern();
  }

  Future<void> _warteschlange = Future.value();

  /// Schreibt nacheinander, damit sich schnelle Änderungen nicht überholen.
  void _speichern() {
    notifyListeners();
    _warteschlange = _warteschlange.then((_) => _schreiben()).catchError((_) {});
  }

  Future<void> _schreiben() async {
    final tmp = File('${_datei.path}.tmp');
    await tmp.writeAsString(jsonEncode({
      'ids': ids,
      'status': status.map((k, v) => MapEntry(k, v.name)),
      'laeuft': laeuft,
      'vorlagen': vorlagen.map((v) => v.toJson()).toList(),
    }));
    await tmp.rename(_datei.path);
  }
}
