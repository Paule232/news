import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../main.dart';
import '../sicherheit.dart';
import '../zeit.dart';
import '../zeit_export.dart';

const gruen = Color(0xFF1D7A46);
const bernstein = Color(0xFFB7791F);

/// Karte oben in der Klientenliste: Dienst beginnen, Pause, beenden.
class DienstKarte extends StatefulWidget {
  const DienstKarte({super.key});
  @override
  State<DienstKarte> createState() => _DienstKarteState();
}

class _DienstKarteState extends State<DienstKarte> {
  Timer? _uhr;

  @override
  void initState() {
    super.initState();
    _uhr = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && arbeitszeit.aktiv != null) setState(() {});
    });
  }

  @override
  void dispose() {
    _uhr?.cancel();
    super.dispose();
  }

  Future<void> _beenden() async {
    final d = arbeitszeit.aktiv;
    if (d == null) return;
    final ja = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Dienst beenden?'),
        content: Text('Heute: ${stunden(d.arbeit())} h Arbeitszeit, ${kmText(d.km)} km gefahren.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Abbrechen')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Beenden')),
        ],
      ),
    );
    if (ja == true) arbeitszeit.beenden();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: arbeitszeit,
      builder: (context, _) {
        final d = arbeitszeit.aktiv;
        final weiss = Colors.white;
        if (d == null) {
          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
              child: Row(children: [
                const Icon(Icons.schedule, size: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: gruen),
                    onPressed: () => arbeitszeit.beginnen(),
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Dienst beginnen'),
                  ),
                ),
                IconButton(
                  tooltip: 'Arbeitszeit-Übersicht',
                  icon: const Icon(Icons.calendar_month),
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ZeitScreen())),
                ),
              ]),
            ),
          );
        }
        final pause = d.offenePause;
        final farbe = pause != null ? bernstein : gruen;
        final zeile = pause != null
            ? 'Pause seit ${uhr(pause.von)} · ${DateTime.now().difference(pause.von).inMinutes} min'
            : 'Seit ${uhr(d.beginn)} · ${stunden(d.arbeit())} h · ${kmText(d.km)} km${d.pausen.isEmpty ? '' : ' · Pause ${d.pausenText}'}';
        return Material(
          color: farbe,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ZeitScreen())),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Icon(pause != null ? Icons.coffee : Icons.schedule, color: weiss, size: 30),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(pause != null ? 'Pause' : 'Im Dienst', style: TextStyle(color: weiss, fontSize: 19, fontWeight: FontWeight.w800)),
                      Text(zeile, style: const TextStyle(color: Colors.white70, fontSize: 14), maxLines: 1, overflow: TextOverflow.ellipsis),
                    ]),
                  ),
                ]),
                if (arbeitszeit.gpsHinweis != null && pause == null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('Kilometer werden nicht gezählt: ${arbeitszeit.gpsHinweis}', style: const TextStyle(color: Colors.white, fontSize: 13)),
                  ),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(foregroundColor: weiss, side: const BorderSide(color: Colors.white70), minimumSize: const Size(48, 46)),
                      onPressed: arbeitszeit.pauseUmschalten,
                      icon: Icon(pause != null ? Icons.play_arrow : Icons.coffee),
                      label: Text(pause != null ? 'Weiter' : 'Pause'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: weiss, foregroundColor: farbe, minimumSize: const Size(48, 46)),
                      onPressed: _beenden,
                      icon: const Icon(Icons.stop),
                      label: const Text('Beenden'),
                    ),
                  ),
                ]),
              ]),
            ),
          ),
        );
      },
    );
  }
}

/// Monatsübersicht mit Export als PDF und CSV.
class ZeitScreen extends StatefulWidget {
  const ZeitScreen({super.key, this.zeitpunkt});

  /// Nur für Tests: fester Monat.
  final DateTime? zeitpunkt;

  @override
  State<ZeitScreen> createState() => _ZeitScreenState();
}

class _ZeitScreenState extends State<ZeitScreen> {
  late int jahr, monat;

  @override
  void initState() {
    super.initState();
    final j = widget.zeitpunkt ?? DateTime.now();
    jahr = j.year;
    monat = j.month;
  }

  void _blaettern(int um) {
    final m = DateTime(jahr, monat + um);
    setState(() {
      jahr = m.year;
      monat = m.month;
    });
  }

  Future<void> _teilen(String art) async {
    final name = Sicherheit.name;
    final Uint8List daten;
    if (art == 'pdf') {
      daten = await pdf(arbeitszeit, jahr, monat, name,
          schrift: await rootBundle.load('assets/fonts/Outfit-400.ttf'), schriftFett: await rootBundle.load('assets/fonts/Outfit-800.ttf'));
    } else {
      daten = csv(arbeitszeit, jahr, monat, name);
    }
    final dir = Directory('${(await getTemporaryDirectory()).path}/export');
    await dir.create(recursive: true);
    final f = File('${dir.path}/${dateiname(name, jahr, monat, art)}');
    await f.writeAsBytes(daten);
    await SharePlus.instance.share(ShareParams(
      files: [XFile(f.path, mimeType: art == 'pdf' ? 'application/pdf' : 'text/csv')],
      subject: 'Arbeitszeit ${monate[monat - 1]} $jahr',
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Arbeitszeit'),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.download),
            tooltip: 'Monat herunterladen',
            onSelected: _teilen,
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'pdf', child: ListTile(leading: Icon(Icons.picture_as_pdf), title: Text('Als PDF'))),
              PopupMenuItem(value: 'csv', child: ListTile(leading: Icon(Icons.table_chart), title: Text('Als Excel-Tabelle (CSV)'))),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => DienstScreen(tag: DateTime(jahr, monat, _vorschlagTag())))),
        icon: const Icon(Icons.add),
        label: const Text('Nachtragen'),
      ),
      body: ListenableBuilder(
        listenable: arbeitszeit,
        builder: (context, _) {
          final tage = arbeitszeit.monat(jahr, monat);
          var summe = Duration.zero;
          var km = 0.0;
          for (final l in tage.values) {
            for (final d in l) {
              summe += d.arbeit();
              km += d.km;
            }
          }
          final s = Theme.of(context).colorScheme;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            children: [
              Row(children: [
                IconButton(onPressed: () => _blaettern(-1), icon: const Icon(Icons.chevron_left), tooltip: 'Vormonat'),
                Expanded(
                  child: Text('${monate[monat - 1]} $jahr', textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                ),
                IconButton(onPressed: () => _blaettern(1), icon: const Icon(Icons.chevron_right), tooltip: 'Nächster Monat'),
              ]),
              const SizedBox(height: 8),
              Row(children: [
                _Kachel('Arbeitszeit', '${stunden(summe)} h', '${dezimal(summe)} Std'),
                const SizedBox(width: 8),
                _Kachel('Gefahren', '${kmText(km)} km', 'per GPS'),
                const SizedBox(width: 8),
                _Kachel('Tage', '${tage.length}', tage.length == 1 ? 'Arbeitstag' : 'Arbeitstage'),
              ]),
              const SizedBox(height: 16),
              if (tage.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('Keine Dienste in diesem Monat.\nMit „Dienst beginnen“ auf der Startseite geht es los.',
                      textAlign: TextAlign.center, style: TextStyle(color: s.onSurfaceVariant)),
                ),
              for (final e in tage.entries.toList().reversed) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 4, left: 4),
                  child: Text('${wochentage[e.key.weekday - 1]}, ${datum(e.key)}', style: TextStyle(fontWeight: FontWeight.w700, color: s.primary)),
                ),
                for (final d in e.value)
                  Card(
                    margin: const EdgeInsets.only(bottom: 6),
                    child: ListTile(
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => DienstScreen(dienst: d))),
                      title: Text('Dienst ${uhr(d.beginn)} – ${d.ende == null ? 'läuft' : uhr(d.ende!)}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(d.pausen.isEmpty
                          ? 'Keine Pause · ${kmText(d.km)} km'
                          : 'Pause ${d.pausenText} (${d.pause().inMinutes} min) · ${kmText(d.km)} km'),
                      trailing: Text('${stunden(d.arbeit())} h', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                    ),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }

  int _vorschlagTag() {
    final h = DateTime.now();
    return h.year == jahr && h.month == monat ? h.day : 1;
  }
}

class _Kachel extends StatelessWidget {
  const _Kachel(this.titel, this.wert, this.unter);
  final String titel, wert, unter;
  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: s.surfaceContainerHigh, borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(titel, style: TextStyle(fontSize: 13, color: s.onSurfaceVariant)),
          FittedBox(child: Text(wert, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
          Text(unter, style: TextStyle(fontSize: 12, color: s.onSurfaceVariant)),
        ]),
      ),
    );
  }
}

/// Einen Dienst korrigieren oder nachtragen.
class DienstScreen extends StatefulWidget {
  const DienstScreen({super.key, this.dienst, this.tag});
  final Dienst? dienst;
  final DateTime? tag;
  @override
  State<DienstScreen> createState() => _DienstScreenState();
}

class _DienstScreenState extends State<DienstScreen> {
  late DateTime tag;
  late TimeOfDay beginn;
  TimeOfDay? ende;
  late List<(TimeOfDay, TimeOfDay?)> pausen;
  final km = TextEditingController();
  String? fehler;

  bool get neu => widget.dienst == null;
  bool get laeuft => widget.dienst?.laeuft ?? false;

  @override
  void initState() {
    super.initState();
    final d = widget.dienst;
    if (d != null) {
      tag = DateTime(d.beginn.year, d.beginn.month, d.beginn.day);
      beginn = TimeOfDay.fromDateTime(d.beginn);
      ende = d.ende == null ? null : TimeOfDay.fromDateTime(d.ende!);
      pausen = [for (final p in d.pausen) (TimeOfDay.fromDateTime(p.von), p.bis == null ? null : TimeOfDay.fromDateTime(p.bis!))];
      km.text = kmText(d.km);
    } else {
      tag = widget.tag ?? DateTime.now();
      beginn = const TimeOfDay(hour: 7, minute: 0);
      ende = const TimeOfDay(hour: 13, minute: 0);
      pausen = [];
      km.text = '0';
    }
  }

  @override
  void dispose() {
    km.dispose();
    super.dispose();
  }

  /// Uhrzeit am Diensttag; liegt sie vor dem Beginn, ist der nächste Tag gemeint (Nachtdienst).
  DateTime _zeit(TimeOfDay t) {
    var z = DateTime(tag.year, tag.month, tag.day, t.hour, t.minute);
    final b = DateTime(tag.year, tag.month, tag.day, beginn.hour, beginn.minute);
    if (z.isBefore(b)) z = z.add(const Duration(days: 1));
    return z;
  }

  Future<TimeOfDay?> _uhr(TimeOfDay start) => showTimePicker(
        context: context,
        initialTime: start,
        builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: w!),
      );

  void _speichern() {
    final kmWert = double.tryParse(km.text.trim().replaceAll(',', '.'));
    if (kmWert == null || kmWert < 0) {
      setState(() => fehler = 'Bitte die Kilometer als Zahl eingeben, z. B. 42,5');
      return;
    }
    final b = DateTime(tag.year, tag.month, tag.day, beginn.hour, beginn.minute);
    final e = laeuft ? null : _zeit(ende!);
    final p = [for (final (von, bis) in pausen) Pause(_zeit(von), bis == null ? null : _zeit(bis))];
    if (laeuft && b.isAfter(DateTime.now())) {
      setState(() => fehler = 'Der Beginn liegt in der Zukunft.');
      return;
    }
    final d = widget.dienst;
    if (d == null) {
      arbeitszeit.hinzufuegen(Dienst(id: DateTime.now().microsecondsSinceEpoch.toRadixString(36), beginn: b, ende: e, pausen: p, meter: kmWert * 1000));
    } else {
      d.beginn = b;
      if (!laeuft) d.ende = e;
      d.pausen
        ..clear()
        ..addAll(p);
      // Nur übernehmen, wenn wirklich geändert (sonst geht Gezähltes durch Rundung verloren).
      if (kmText(kmWert) != kmText(d.km)) d.meter = kmWert * 1000;
      arbeitszeit.geaendert();
    }
    Navigator.pop(context);
  }

  Future<void> _loeschen() async {
    final ja = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Dienst löschen?'),
        content: const Text('Die Zeiten und Kilometer dieses Dienstes werden entfernt.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Abbrechen')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Löschen')),
        ],
      ),
    );
    if (ja != true || !mounted) return;
    arbeitszeit.loeschen(widget.dienst!);
    Navigator.pop(context);
  }

  Widget _zeitFeld(String titel, TimeOfDay? t, ValueChanged<TimeOfDay> neu, {String leer = '–'}) => ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(titel),
        trailing: Text(t == null ? leer : t.format24(), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
        onTap: t == null && leer == 'läuft'
            ? null
            : () async {
                final r = await _uhr(t ?? TimeOfDay.now());
                if (r != null) setState(() => neu(r));
              },
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(neu ? 'Dienst nachtragen' : 'Dienst bearbeiten'),
        actions: [if (!neu) IconButton(onPressed: _loeschen, icon: const Icon(Icons.delete_outline), tooltip: 'Löschen')],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Tag'),
            trailing: Text('${wochentage[tag.weekday - 1]}, ${datum(tag)}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            onTap: () async {
              final r = await showDatePicker(context: context, initialDate: tag, firstDate: DateTime(2024), lastDate: DateTime.now().add(const Duration(days: 1)));
              if (r != null) setState(() => tag = r);
            },
          ),
          _zeitFeld('Dienstbeginn', beginn, (t) => beginn = t),
          const Divider(),
          Row(children: [
            const Expanded(child: Text('Pausen (von – bis)', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
            TextButton.icon(
              onPressed: () {
                final von = TimeOfDay(hour: (beginn.hour + 3) % 24, minute: beginn.minute);
                setState(() => pausen.add((von, TimeOfDay(hour: (von.hour + (von.minute + 30) ~/ 60) % 24, minute: (von.minute + 30) % 60))));
              },
              icon: const Icon(Icons.add),
              label: const Text('Pause'),
            ),
          ]),
          if (pausen.isEmpty) const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('Keine Pause eingetragen.')),
          for (var i = 0; i < pausen.length; i++)
            Card(
              margin: const EdgeInsets.only(bottom: 6),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(children: [
                  TextButton(
                    onPressed: () async {
                      final r = await _uhr(pausen[i].$1);
                      if (r != null) setState(() => pausen[i] = (r, pausen[i].$2));
                    },
                    child: Text(pausen[i].$1.format24(), style: const TextStyle(fontSize: 18)),
                  ),
                  const Text('bis'),
                  TextButton(
                    onPressed: () async {
                      final r = await _uhr(pausen[i].$2 ?? TimeOfDay.now());
                      if (r != null) setState(() => pausen[i] = (pausen[i].$1, r));
                    },
                    child: Text(pausen[i].$2?.format24() ?? 'läuft', style: const TextStyle(fontSize: 18)),
                  ),
                  const Spacer(),
                  IconButton(onPressed: () => setState(() => pausen.removeAt(i)), icon: const Icon(Icons.close), tooltip: 'Pause entfernen'),
                ]),
              ),
            ),
          const Divider(),
          _zeitFeld('Dienstende', ende, (t) => ende = t, leer: 'läuft'),
          const Divider(),
          const SizedBox(height: 8),
          TextField(
            controller: km,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Gefahrene Kilometer', suffixText: 'km', helperText: 'Von Arrivo per GPS gemessen, hier korrigierbar'),
          ),
          if (fehler != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(fehler!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
          const SizedBox(height: 20),
          FilledButton(onPressed: _speichern, child: const Text('Speichern')),
        ],
      ),
    );
  }
}

extension on TimeOfDay {
  String format24() => '${zweistellig(hour)}:${zweistellig(minute)}';
}
