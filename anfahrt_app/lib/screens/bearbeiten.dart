import 'package:flutter_map/flutter_map.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../geo.dart';
import '../main.dart';
import '../model.dart';
import '../standort.dart';
import 'karte.dart';
import 'karte_waehlen.dart';
import 'weg_aufzeichnen.dart';

class BearbeitenScreen extends StatefulWidget {
  const BearbeitenScreen({super.key, this.original});
  final Klient? original;
  @override
  State<BearbeitenScreen> createState() => _BearbeitenScreenState();
}

class _BearbeitenScreenState extends State<BearbeitenScreen> {
  late final Klient d = widget.original?.kopie() ?? Klient(id: 'k${DateTime.now().millisecondsSinceEpoch}');
  late final AdressTeile? _teile = adresseZerlegen(d.adr);
  late final Map<String, TextEditingController> c = {
    'kz': TextEditingController(text: d.kz),
    'name': TextEditingController(text: d.name),
    'str': TextEditingController(text: _teile?.strasse ?? d.adr),
    'nr': TextEditingController(text: _teile?.nr ?? ''),
    'plz': TextEditingController(text: _teile?.plz ?? ''),
    'ort': TextEditingController(text: _teile?.ort ?? ''),
    'parkNote': TextEditingController(text: d.parkNote),
    'weg': TextEditingController(text: d.weg),
    'klingel': TextEditingController(text: d.klingel),
    'etage': TextEditingController(text: d.etage),
    'schl': TextEditingController(text: d.schl),
    'code': TextEditingController(text: d.code),
    'hin': TextEditingController(text: d.hin),
  };
  final Set<String> neueFotos = {};
  bool geaendert = false;
  bool gespeichert = false;
  String? sucht; // 'park' oder 'ein', während GPS läuft

  // Adressprüfung
  late String? geprueftFuer = d.adrPunkt != null ? _adresse : null;
  bool prueft = false;
  String? pruefMeldung;
  bool nichtGefunden = false;
  final ortFokus = FocusNode();

  /// Die Adresse aus den Einzelfeldern: „Hauptstraße 5, 12345 Musterstadt“.
  String get _adresse {
    final str = c['str']!.text.trim(), nr = c['nr']!.text.trim(), plz = c['plz']!.text.trim(), ort = c['ort']!.text.trim();
    if (str.isEmpty && plz.isEmpty && ort.isEmpty) return '';
    return [
      [str, nr].where((x) => x.isNotEmpty).join(' '),
      [plz, ort].where((x) => x.isNotEmpty).join(' '),
    ].where((x) => x.isNotEmpty).join(', ');
  }

  bool get _geprueft => d.adrPunkt != null && geprueftFuer == _adresse;

  /// Bekannte Orte (mit PLZ) aus den vorhandenen Klienten.
  late final Map<String, String> _plzOrt = {
    for (final k in store.klienten)
      if (adresseZerlegen(k.adr) case AdressTeile(:final plz?, :final ort?)) plz: ort,
  };
  late final List<String> _orte = {
    for (final k in store.klienten)
      if (adresseZerlegen(k.adr)?.ort case final o? when o.isNotEmpty) o,
  }.toList()
    ..sort();

  void _adresseGeaendert() {
    final plz = c['plz']!.text.trim();
    if (plz.length == 5 && c['ort']!.text.trim().isEmpty && _plzOrt[plz] != null) {
      c['ort']!.text = _plzOrt[plz]!;
    }
    setState(() {
      geaendert = true;
      if (!_geprueft) {
        pruefMeldung = null;
        nichtGefunden = false;
      }
    });
  }

  Future<void> _pruefen() async {
    final a = _adresse;
    if (a.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() {
      prueft = true;
      pruefMeldung = null;
      nichtGefunden = false;
    });
    try {
      final f = await adresseFinden(a);
      if (!mounted) return;
      setState(() {
        if (f == null) {
          nichtGefunden = true;
          pruefMeldung = 'Nicht gefunden. Bitte Schreibweise prüfen oder das Haus auf der Karte antippen.';
        } else {
          d.adrPunkt = f.punkt;
          geprueftFuer = a;
          geaendert = true;
          pruefMeldung = f.ungefaehr ? 'Nur die Straße bzw. der Ort wurde gefunden. Bitte auf der Karte das Haus antippen.' : null;
        }
      });
    } on SucheNichtErreichbar {
      if (mounted) setState(() => pruefMeldung = 'Keine Internetverbindung. Prüfen geht später auch noch.');
    } finally {
      if (mounted) setState(() => prueft = false);
    }
  }

  Future<void> _hausAufKarte() async {
    final a = _adresse;
    final p = await Navigator.push<LatLng>(
      context,
      MaterialPageRoute(builder: (_) => KarteWaehlenScreen(titel: 'Haus antippen', start: d.adrPunkt, adresse: a, farbe: nachtblau)),
    );
    if (p == null || !mounted) return;
    setState(() {
      d.adrPunkt = p;
      geprueftFuer = a;
      geaendert = true;
      pruefMeldung = null;
      nichtGefunden = false;
    });
  }

  @override
  void dispose() {
    for (final x in c.values) {
      x.dispose();
    }
    ortFokus.dispose();
    super.dispose();
  }

  void _markieren() => geaendert = true;

  Future<void> _speichern() async {
    final kz = c['kz']!.text.trim(), name = c['name']!.text.trim();
    if (kz.isEmpty && name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Bitte den Nachnamen oder ein Kürzel eintragen.')));
      return;
    }
    d
      ..kz = kz.isEmpty ? name.substring(0, name.length.clamp(0, 3)).toUpperCase() : kz
      ..name = name
      ..adr = _adresse
      ..parkNote = c['parkNote']!.text.trim()
      ..weg = c['weg']!.text.trim()
      ..klingel = c['klingel']!.text.trim()
      ..etage = c['etage']!.text.trim()
      ..schl = c['schl']!.text.trim()
      ..code = c['code']!.text.trim()
      ..hin = c['hin']!.text.trim();
    if (!_geprueft) {
      d.adrPunkt = null;
      // Ungeprüfte Adresse still im Hintergrund suchen; nur ein genauer Treffer wird übernommen.
      if (d.adr.isNotEmpty) {
        try {
          final f = await adresseFinden(d.adr).timeout(const Duration(seconds: 10));
          if (f != null && !f.ungefaehr) d.adrPunkt = f.punkt;
        } catch (_) {}
      }
    }
    await store.speichern(d);
    gespeichert = true;
    if (mounted) Navigator.pop(context);
  }

  /// Beim Abbrechen: frisch aufgenommene Fotos wieder löschen.
  Future<void> _verwerfen() async {
    for (final f in d.fotos.where((f) => neueFotos.contains(f.datei))) {
      try {
        await store.fotoDatei(f).delete();
      } catch (_) {}
    }
  }

  /// Punkt per GPS setzen und gleich danach ein Foto von dieser Stelle machen.
  Future<void> _gps(String welcher) async {
    final typ = welcher == 'park' ? 'Parkplatz' : 'Eingang';
    setState(() => sucht = welcher);
    ({LatLng punkt, double genauigkeit})? r;
    try {
      r = await hierStehe();
      setState(() {
        if (welcher == 'park') {
          d.park = r!.punkt;
        } else {
          d.ein = r!.punkt;
        }
        geaendert = true;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
      }
      return;
    } finally {
      if (mounted) setState(() => sucht = null);
    }
    // Kamera öffnen; abbrechen ist erlaubt, der Punkt bleibt gesetzt.
    final x = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 1800, maxHeight: 1800, imageQuality: 80);
    if (x != null) {
      final f = await store.fotoUebernehmen(x.path, typ, punkt: r.punkt);
      neueFotos.add(f.datei);
      if (!mounted) return;
      setState(() {
        // Das neue Foto zeigt diese Stelle; ältere derselben Art rücken nach hinten.
        d.fotos.insert(0, f);
        geaendert = true;
      });
    }
    if (mounted) {
      final m = r.genauigkeit;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('$typ gesetzt${x != null ? ' mit Foto' : ''}, '
            '${m <= 15 ? 'auf etwa ${m.round()} m genau.' : 'aber nur auf etwa ${m.round()} m genau. Auf der Karte kannst du ihn nachschieben.'}'),
      ));
    }
  }

  void _fotoWeg(Foto f) {
    d.fotos.remove(f);
    if (neueFotos.remove(f.datei)) {
      store.fotoDatei(f).delete().then((_) {}, onError: (_) {});
    }
  }

  Future<void> _wegAufzeichnen() async {
    final r = await Navigator.push<WegErgebnis>(
      context,
      MaterialPageRoute(builder: (_) => WegAufzeichnenScreen(titel: c['name']!.text.trim().isNotEmpty ? c['name']!.text.trim() : 'Klient', park: d.park)),
    );
    if (r == null || !mounted) return;
    setState(() {
      for (final alt in d.stationen) {
        _fotoWeg(alt);
      }
      d.pfad = r.pfad;
      for (final f in r.stationen) {
        neueFotos.add(f.datei);
        d.fotos.add(f);
      }
      if (r.park != null && d.park == null) d.park = r.park;
      if (r.ein != null) d.ein = r.ein;
      if (r.einFoto != null) {
        neueFotos.add(r.einFoto!.datei);
        d.fotos.insert(0, r.einFoto!);
      }
      geaendert = true;
    });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('Weg gespeichert: ${strecke(d.pfadLaenge)}, ${r.stationen.length} Fotostellen. Eingang ist gesetzt. Zum Schluss oben auf „Speichern“ tippen.'),
    ));
  }

  Future<void> _karte(String welcher) async {
    final start = (welcher == 'park' ? d.park : d.ein) ?? d.park ?? d.ein;
    final p = await Navigator.push<LatLng>(
      context,
      MaterialPageRoute(builder: (_) => KarteWaehlenScreen(titel: welcher == 'park' ? 'Parkplatz wählen' : 'Eingang wählen', start: start, adresse: _adresse, farbe: welcher == 'park' ? blau : orange)),
    );
    if (p != null) {
      setState(() {
        if (welcher == 'park') {
          d.park = p;
        } else {
          d.ein = p;
        }
        geaendert = true;
      });
    }
  }

  Future<void> _foto(ImageSource quelle) async {
    final picker = ImagePicker();
    final List<XFile> bilder;
    if (quelle == ImageSource.camera) {
      final x = await picker.pickImage(source: ImageSource.camera, maxWidth: 1800, maxHeight: 1800, imageQuality: 80);
      bilder = x == null ? [] : [x];
    } else {
      bilder = await picker.pickMultiImage(maxWidth: 1800, maxHeight: 1800, imageQuality: 80);
    }
    for (final b in bilder) {
      final typ = d.fotos.isEmpty ? 'Hausansicht' : (d.fotos.any((f) => f.typ == 'Eingang') ? 'Sonstiges' : 'Eingang');
      final f = await store.fotoUebernehmen(b.path, typ);
      neueFotos.add(f.datei);
      setState(() {
        d.fotos.add(f);
        geaendert = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget feld(String k, String label, {String? hint, int zeilen = 1, TextInputType? typ}) => Padding(
          padding: const EdgeInsets.only(top: 14),
          child: TextField(
            controller: c[k],
            minLines: zeilen,
            maxLines: zeilen == 1 ? 1 : 6,
            keyboardType: typ ?? (zeilen > 1 ? TextInputType.multiline : TextInputType.text),
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => _markieren(),
            decoration: InputDecoration(labelText: label, hintText: hint),
          ),
        );

    Widget adressFeld(String k, String label, {TextInputType? typ, TextCapitalization gross = TextCapitalization.none, int? laenge}) => Padding(
          padding: const EdgeInsets.only(top: 14),
          child: TextField(
            controller: c[k],
            keyboardType: typ,
            textCapitalization: gross,
            maxLength: laenge,
            onChanged: (_) => _adresseGeaendert(),
            decoration: InputDecoration(labelText: label, counterText: ''),
          ),
        );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (!geaendert || gespeichert) {
          await _verwerfen();
          if (context.mounted) Navigator.pop(context);
          return;
        }
        final weg = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Änderungen verwerfen?'),
            content: const Text('Was du hier eingetragen hast, wird nicht gespeichert.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Weiter bearbeiten')),
              TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Verwerfen')),
            ],
          ),
        );
        if (weg == true) {
          await _verwerfen();
          if (context.mounted) Navigator.pop(context);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.original == null ? 'Neuer Klient' : 'Bearbeiten'),
          actions: [TextButton(onPressed: _speichern, child: const Text('Speichern', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)))],
        ),
        body: ListView(padding: EdgeInsets.fromLTRB(16, 4, 16, 40 + MediaQuery.paddingOf(context).bottom), children: [
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'Frau', label: Text('Frau'), icon: Icon(Icons.woman)),
                ButtonSegment(value: 'Herr', label: Text('Herr'), icon: Icon(Icons.man)),
              ],
              selected: {if (d.anrede.isNotEmpty) d.anrede},
              emptySelectionAllowed: true,
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() {
                d.anrede = s.firstOrNull ?? '';
                geaendert = true;
              }),
            ),
          ),
          Row(children: [
            Expanded(flex: 3, child: feld('name', 'Nachname', hint: 'z. B. Müller')),
            const SizedBox(width: 10),
            Expanded(flex: 2, child: feld('kz', 'Kürzel', hint: 'optional')),
          ]),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('Bitte keine Diagnosen eintragen. Alles bleibt nur auf diesem Handy, geschützt mit deiner PIN.', style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
          ),
          const Padding(
            padding: EdgeInsets.only(top: 18),
            child: Text('Adresse', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          ),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(flex: 3, child: adressFeld('str', 'Straße', typ: TextInputType.streetAddress, gross: TextCapitalization.words)),
            const SizedBox(width: 10),
            Expanded(child: adressFeld('nr', 'Nr.', gross: TextCapitalization.characters)),
          ]),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: adressFeld('plz', 'PLZ', typ: TextInputType.number, laenge: 5)),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: Padding(
                padding: const EdgeInsets.only(top: 14),
                child: RawAutocomplete<String>(
                  textEditingController: c['ort'],
                  focusNode: ortFokus,
                  optionsBuilder: (v) {
                    final q = v.text.trim().toLowerCase();
                    if (q.isEmpty) return const [];
                    return _orte.where((o) => o.toLowerCase().startsWith(q) && o.toLowerCase() != q);
                  },
                  onSelected: (_) => _adresseGeaendert(),
                  fieldViewBuilder: (context, ctrl, fokus, fertig) => TextField(
                    controller: ctrl,
                    focusNode: fokus,
                    textCapitalization: TextCapitalization.words,
                    onChanged: (_) => _adresseGeaendert(),
                    decoration: const InputDecoration(labelText: 'Ort'),
                  ),
                  optionsViewBuilder: (context, waehlen, optionen) => Align(
                    alignment: Alignment.topLeft,
                    child: Material(
                      elevation: 4,
                      borderRadius: BorderRadius.circular(8),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 220, maxWidth: 260),
                        child: ListView(
                          padding: EdgeInsets.zero,
                          shrinkWrap: true,
                          children: [for (final o in optionen) ListTile(title: Text(o), onTap: () => waehlen(o))],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ]),
          _AdressPruefung(
            punkt: _geprueft ? d.adrPunkt : null,
            prueft: prueft,
            meldung: pruefMeldung,
            nichtGefunden: nichtGefunden,
            leer: _adresse.isEmpty,
            onPruefen: _pruefen,
            onKarte: _hausAufKarte,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Als „Neu“ markieren'),
            value: d.neu,
            onChanged: (v) => setState(() {
              d.neu = v;
              geaendert = true;
            }),
          ),
          _PinKarte(
            titel: 'Parkplatz',
            farbe: blau,
            punkt: d.park,
            foto: d.fotoVom('Parkplatz'),
            laedt: sucht == 'park',
            onGps: () => _gps('park'),
            onKarte: () => _karte('park'),
            onWeg: () => setState(() {
              d.park = null;
              geaendert = true;
            }),
          ),
          feld('parkNote', 'Hinweis zum Parken', hint: 'z. B. Besucherparkplatz, nach 8 Uhr voll', zeilen: 2),
          _WegKarte(
            klient: d,
            onAufzeichnen: _wegAufzeichnen,
            onLoeschen: () => setState(() {
              for (final f in d.stationen) {
                _fotoWeg(f);
              }
              d.pfad = [];
              geaendert = true;
            }),
          ),
          _PinKarte(
            titel: 'Eingang',
            farbe: orange,
            punkt: d.ein,
            foto: d.fotoVom('Eingang'),
            laedt: sucht == 'ein',
            onGps: () => _gps('ein'),
            onKarte: () => _karte('ein'),
            onWeg: () => setState(() {
              d.ein = null;
              geaendert = true;
            }),
          ),
          feld('weg', 'Weg vom Parkplatz zur Tür', hint: 'z. B. Durch den Torbogen, dann rechts in den Hof', zeilen: 2),
          Row(children: [
            Expanded(child: feld('klingel', 'Klingel', hint: 'Name, Position')),
            const SizedBox(width: 10),
            Expanded(child: feld('etage', 'Etage', hint: 'z. B. 2. OG')),
          ]),
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: DropdownButtonFormField<String>(
              initialValue: d.aufzug,
              decoration: const InputDecoration(labelText: 'Aufzug'),
              items: const [
                DropdownMenuItem(value: '', child: Text('Unbekannt')),
                DropdownMenuItem(value: 'ja', child: Text('Ja')),
                DropdownMenuItem(value: 'nein', child: Text('Nein')),
              ],
              onChanged: (v) => setState(() {
                d.aufzug = v ?? '';
                geaendert = true;
              }),
            ),
          ),
          feld('schl', 'Schlüssel', hint: 'z. B. Schlüsselbox links neben der Tür'),
          feld('code', 'Code der Schlüsselbox', hint: 'wird verdeckt angezeigt'),
          feld('hin', 'Gut zu wissen', hint: 'z. B. Hund, Katze nicht rauslassen, Klingel defekt', zeilen: 3),
          const SizedBox(height: 20),
          const Text('Fotos', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          if (d.fotos.isNotEmpty)
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: .82,
              children: [
                for (final f in d.fotos)
                  Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Expanded(
                      child: Stack(fit: StackFit.expand, children: [
                        ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.file(store.fotoDatei(f), fit: BoxFit.cover, cacheWidth: 500)),
                        Positioned(
                          top: 4,
                          right: 4,
                          child: IconButton.filled(
                            style: IconButton.styleFrom(backgroundColor: Colors.black54),
                            icon: const Icon(Icons.close, color: Colors.white),
                            tooltip: 'Foto entfernen',
                            onPressed: () => setState(() {
                              d.fotos.remove(f);
                              geaendert = true;
                            }),
                          ),
                        ),
                      ]),
                    ),
                    DropdownButton<String>(
                      value: fotoTypen.contains(f.typ) ? f.typ : 'Sonstiges',
                      isExpanded: true,
                      items: [for (final t in fotoTypen) DropdownMenuItem(value: t, child: Text(t))],
                      onChanged: (v) => setState(() {
                        f.typ = v ?? f.typ;
                        geaendert = true;
                      }),
                    ),
                  ]),
              ],
            ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: () => _foto(ImageSource.camera),
                icon: const Icon(Icons.photo_camera),
                label: const Text('Foto machen'),
                style: FilledButton.styleFrom(minimumSize: const Size(48, 52)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _foto(ImageSource.gallery),
                icon: const Icon(Icons.photo_library),
                label: const Text('Aus Galerie'),
                style: OutlinedButton.styleFrom(minimumSize: const Size(48, 52)),
              ),
            ),
          ]),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('Am hilfreichsten: Hausansicht von der Straße, der Weg, die Eingangstür und das Klingelschild.',
                style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
          ),
          const SizedBox(height: 24),
          FilledButton(onPressed: _speichern, child: const Text('Speichern')),
        ]),
      ),
    );
  }
}

class _PinKarte extends StatelessWidget {
  const _PinKarte({
    required this.titel,
    required this.farbe,
    required this.punkt,
    required this.foto,
    required this.laedt,
    required this.onGps,
    required this.onKarte,
    required this.onWeg,
  });
  final String titel;
  final Color farbe;
  final LatLng? punkt;
  final Foto? foto;
  final bool laedt;
  final VoidCallback onGps, onKarte, onWeg;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(top: 18),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: .6),
        borderRadius: BorderRadius.circular(14),
        border: Border(left: BorderSide(color: farbe, width: 6)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          if (foto != null)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.file(store.fotoDatei(foto!), width: 64, height: 64, fit: BoxFit.cover, cacheWidth: 192),
              ),
            ),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(titel, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              Text(punkt != null ? 'Gesetzt: ${koord(punkt!)}' : 'Noch nicht gesetzt',
                  style: TextStyle(color: punkt != null ? Colors.green.shade700 : cs.onSurfaceVariant, fontWeight: FontWeight.w600)),
            ]),
          ),
          if (punkt != null) IconButton(onPressed: onWeg, icon: const Icon(Icons.delete_outline), tooltip: '$titel entfernen'),
        ]),
        const SizedBox(height: 10),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: farbe, foregroundColor: Colors.white, minimumSize: const Size(48, 52)),
          onPressed: laedt ? null : onGps,
          icon: laedt
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.add_a_photo),
          label: Text(laedt ? 'Suche GPS …' : 'Hier stehe ich + Foto'),
        ),
        const SizedBox(height: 6),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size(48, 44)),
          onPressed: onKarte,
          icon: const Icon(Icons.map),
          label: const Text('Auf der Karte setzen oder verschieben'),
        ),
      ]),
    );
  }
}

class _WegKarte extends StatelessWidget {
  const _WegKarte({required this.klient, required this.onAufzeichnen, required this.onLoeschen});
  final Klient klient;
  final VoidCallback onAufzeichnen, onLoeschen;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final da = klient.pfad.length >= 2;
    final st = klient.stationen;
    return Container(
      margin: const EdgeInsets.only(top: 18),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: orange.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: orange, width: 1.5),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Icon(Icons.directions_walk, color: orange),
          const SizedBox(width: 8),
          const Expanded(child: Text('Weg zur Tür', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
          if (da) IconButton(onPressed: onLoeschen, icon: const Icon(Icons.delete_outline), tooltip: 'Aufgezeichneten Weg löschen'),
        ]),
        Text(
          da
              ? 'Aufgezeichnet: ${strecke(klient.pfadLaenge)}, ${st.length} ${st.length == 1 ? 'Fotostelle' : 'Fotostellen'}'
              : 'Vom Parkplatz zur Tür gehen und unterwegs Fotos machen. Beim nächsten Mal führt die App genau diesen Weg.',
          style: TextStyle(color: da ? Colors.green.shade700 : cs.onSurfaceVariant, fontWeight: da ? FontWeight.w600 : FontWeight.w400),
        ),
        if (st.isNotEmpty) ...[
          const SizedBox(height: 8),
          SizedBox(
            height: 56,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final f in st)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.file(store.fotoDatei(f), width: 56, height: 56, fit: BoxFit.cover, cacheWidth: 168),
                  ),
                ),
            ]),
          ),
        ],
        const SizedBox(height: 10),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: orange, foregroundColor: Colors.white, minimumSize: const Size(48, 52)),
          onPressed: onAufzeichnen,
          icon: const Icon(Icons.fiber_manual_record),
          label: Text(da ? 'Neu aufzeichnen' : 'Weg aufzeichnen'),
        ),
      ]),
    );
  }
}

/// Unter der Adresse: „Adresse prüfen“ bzw. Vorschau des gefundenen Hauses.
class _AdressPruefung extends StatelessWidget {
  const _AdressPruefung({
    required this.punkt,
    required this.prueft,
    required this.meldung,
    required this.nichtGefunden,
    required this.leer,
    required this.onPruefen,
    required this.onKarte,
  });
  final LatLng? punkt;
  final bool prueft, nichtGefunden, leer;
  final String? meldung;
  final VoidCallback onPruefen, onKarte;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final p = punkt;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (p == null)
          OutlinedButton.icon(
            onPressed: leer || prueft ? null : onPruefen,
            icon: prueft ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.5)) : const Icon(Icons.travel_explore),
            label: Text(prueft ? 'Suche …' : 'Adresse prüfen'),
          )
        else ...[
          Row(children: [
            const Icon(Icons.check_circle, color: Color(0xFF1D7A46)),
            const SizedBox(width: 8),
            const Expanded(child: Text('Adresse gefunden – Arrivo findet hierher.', style: TextStyle(fontWeight: FontWeight.w600))),
            TextButton(onPressed: onKarte, child: const Text('Korrigieren')),
          ]),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              height: 150,
              child: IgnorePointer(
                child: FlutterMap(
                  key: ValueKey(p),
                  options: MapOptions(initialCenter: p, initialZoom: 17),
                  children: [
                    ...kartenEbenen(KartenArt.strasse),
                    MarkerLayer(markers: [zielMarker(p, farbe: nachtblau, kind: const Icon(Icons.home, color: Colors.white, size: 22))]),
                  ],
                ),
              ),
            ),
          ),
        ],
        if (meldung != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(meldung!, style: TextStyle(color: p == null && nichtGefunden ? cs.error : const Color(0xFFB7791F), fontWeight: FontWeight.w600)),
          ),
        if (nichtGefunden && p == null)
          TextButton.icon(onPressed: onKarte, icon: const Icon(Icons.map), label: const Text('Haus auf der Karte antippen')),
      ]),
    );
  }
}
