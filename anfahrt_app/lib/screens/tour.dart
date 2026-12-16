import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../model.dart';
import '../tour.dart';
import 'navigation.dart';

/// Tour planen: Patienten auswählen, Reihenfolge verschieben, starten.
class TourScreen extends StatelessWidget {
  const TourScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([touren, store]),
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final liste = touren.klienten(store);
        final (nr, gesamt) = touren.stand(store);
        final aktuell = touren.aktueller(store);
        return Scaffold(
          appBar: AppBar(
            title: const Text('Meine Tour'),
            actions: [
              PopupMenuButton<String>(
                onSelected: (v) => _menue(context, v),
                itemBuilder: (_) => [
                  if (liste.isNotEmpty) const PopupMenuItem(value: 'speichern', child: Text('Als Stammtour speichern')),
                  if (touren.vorlagen.isNotEmpty) const PopupMenuItem(value: 'vorlagen', child: Text('Stammtouren verwalten')),
                  if (liste.isNotEmpty) const PopupMenuItem(value: 'leeren', child: Text('Tour leeren')),
                ],
              ),
            ],
          ),
          body: liste.isEmpty
              ? _Leer(onAuswahl: () => _auswaehlen(context))
              : Column(children: [
                  if (touren.laeuft)
                    Container(
                      width: double.infinity,
                      color: const Color(0xFF1D7A46),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      child: Text(
                        aktuell == null ? 'Alle Patienten erledigt.' : 'Tour läuft · als Nächstes $nr/$gesamt: ${aktuell.titel}',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15),
                      ),
                    ),
                  Expanded(
                    child: ReorderableListView.builder(
                      padding: const EdgeInsets.fromLTRB(8, 8, 8, 16),
                      buildDefaultDragHandles: false,
                      itemCount: liste.length,
                      onReorderItem: (alt, neu) {
                        final ids = liste.map((k) => k.id).toList();
                        ids.insert(neu, ids.removeAt(alt));
                        touren.reihenfolge(ids);
                      },
                      itemBuilder: (context, i) => _Eintrag(key: ValueKey(liste[i].id), k: liste[i], nr: i + 1, index: i),
                    ),
                  ),
                  Material(
                    elevation: 6,
                    color: cs.surface,
                    child: SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                        child: Row(children: [
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(minimumSize: const Size(48, 52)),
                            onPressed: () => _auswaehlen(context),
                            icon: const Icon(Icons.playlist_add),
                            label: const Text('Patienten'),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(backgroundColor: orange),
                              onPressed: () => _starten(context),
                              icon: const Icon(Icons.navigation),
                              label: Text(touren.laeuft && aktuell != null ? 'Weiter ($nr/$gesamt)' : 'Tour starten'),
                            ),
                          ),
                        ]),
                      ),
                    ),
                  ),
                ]),
        );
      },
    );
  }

  void _auswaehlen(BuildContext context) => Navigator.push(context, MaterialPageRoute(builder: (_) => const TourAuswahlScreen()));

  Future<void> _starten(BuildContext context) async {
    var k = touren.aktueller(store);
    if (!touren.laeuft || k == null) {
      if (touren.laeuft && k == null) {
        final neu = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Tour neu starten?'),
            content: const Text('Alle Patienten sind schon erledigt. Die Tour beginnt wieder bei Patient 1.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Abbrechen')),
              TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Neu starten')),
            ],
          ),
        );
        if (neu != true) return;
      }
      touren.starten();
      k = touren.aktueller(store);
      if (arbeitszeit.aktiv == null && context.mounted) {
        final dienst = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Dienst beginnen?'),
            content: const Text('Arbeitszeit und Kilometer ab jetzt erfassen.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Nein')),
              TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Ja, Dienst beginnen')),
            ],
          ),
        );
        if (dienst == true) await arbeitszeit.beginnen();
      }
    }
    if (k == null || !context.mounted) return;
    Navigator.push(context, MaterialPageRoute(builder: (_) => NavigationScreen(klient: k!, inTour: true)));
  }

  Future<void> _menue(BuildContext context, String v) async {
    switch (v) {
      case 'leeren':
        final ja = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Tour leeren?'),
            content: const Text('Die Patienten bleiben in Arrivo gespeichert, nur die Tour wird geleert.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Abbrechen')),
              TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Leeren')),
            ],
          ),
        );
        if (ja == true) touren.leeren();
      case 'speichern':
        final c = TextEditingController(text: touren.vorlagen.isEmpty ? 'Frühdienst' : '');
        final name = await showDialog<String>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Als Stammtour speichern'),
            content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              TextField(
                controller: c,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Name, z. B. „Frühdienst Mo–Fr“'),
                onSubmitted: (t) => Navigator.pop(ctx, t),
              ),
              if (touren.vorlagen.isNotEmpty) ...[
                const SizedBox(height: 10),
                const Text('Oder eine vorhandene überschreiben:'),
                Wrap(spacing: 6, children: [
                  for (final v in touren.vorlagen) ActionChip(label: Text(v.name), onPressed: () => Navigator.pop(ctx, v.name)),
                ]),
              ],
            ]),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Abbrechen')),
              TextButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Speichern')),
            ],
          ),
        );
        if (name != null && name.trim().isNotEmpty) {
          touren.vorlageSpeichern(name.trim());
          if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Stammtour „${name.trim()}“ gespeichert.')));
        }
      case 'vorlagen':
        await showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          builder: (ctx) => ListenableBuilder(
            listenable: touren,
            builder: (ctx, _) => SafeArea(
              child: ListView(shrinkWrap: true, children: [
                const Padding(padding: EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text('Stammtouren', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
                if (touren.vorlagen.isEmpty) const ListTile(title: Text('Keine Stammtouren mehr.')),
                for (final v in touren.vorlagen)
                  ListTile(
                    title: Text(v.name),
                    subtitle: Text('${v.ids.where((i) => store.finde(i) != null).length} Patienten'),
                    trailing: IconButton(icon: const Icon(Icons.delete_outline), tooltip: 'Löschen', onPressed: () => touren.vorlageLoeschen(v)),
                  ),
              ]),
            ),
          ),
        );
    }
  }
}

class _Eintrag extends StatelessWidget {
  const _Eintrag({super.key, required this.k, required this.nr, required this.index});
  final Klient k;
  final int nr, index;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final st = touren.laeuft ? touren.statusVon(k.id) : Status.offen;
    final aktuell = touren.laeuft && touren.aktueller(store)?.id == k.id;
    final farbe = switch (st) {
      Status.fertig => const Color(0xFF1D7A46),
      Status.ausgelassen => cs.outline,
      Status.offen => aktuell ? orange : blau,
    };
    return Dismissible(
      key: ValueKey('weg-${k.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        color: cs.errorContainer,
        child: Icon(Icons.remove_circle_outline, color: cs.onErrorContainer),
      ),
      onDismissed: (_) {
        final pos = touren.ids.indexOf(k.id);
        touren.entfernen(k.id);
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(SnackBar(
            content: Text('${k.titel} aus der Tour genommen.'),
            action: SnackBarAction(label: 'Rückgängig', onPressed: () => touren.einfuegen(pos, k.id)),
          ));
      },
      child: Card(
        margin: const EdgeInsets.symmetric(vertical: 4),
        color: aktuell ? orange.withValues(alpha: .10) : null,
        child: ListTile(
          contentPadding: const EdgeInsets.only(left: 12, right: 4),
          leading: CircleAvatar(
            backgroundColor: farbe,
            foregroundColor: Colors.white,
            child: st == Status.fertig
                ? const Icon(Icons.check)
                : st == Status.ausgelassen
                    ? const Icon(Icons.redo)
                    : Text('$nr', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
          ),
          title: Text(k.titel,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 17,
                decoration: st == Status.fertig ? TextDecoration.lineThrough : null,
              )),
          subtitle: Text(
            st == Status.ausgelassen ? 'Übersprungen – antippen, um doch noch hinzufahren' : (k.adr.isNotEmpty ? k.adr : 'Keine Adresse'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          onTap: st == Status.offen ? null : () => touren.setzen(k.id, Status.offen),
          trailing: ReorderableDragStartListener(
            index: index,
            child: const Padding(padding: EdgeInsets.all(12), child: Icon(Icons.drag_handle)),
          ),
        ),
      ),
    );
  }
}

class _Leer extends StatelessWidget {
  const _Leer({required this.onAuswahl});
  final VoidCallback onAuswahl;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListView(padding: const EdgeInsets.all(24), children: [
      const Icon(Icons.route, size: 64, color: orange),
      const SizedBox(height: 12),
      const Text('Tour planen', textAlign: TextAlign.center, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      Text(
        'Tippe die Patienten in der Reihenfolge an, in der du fährst. Verschieben kannst du sie danach am Griff rechts.',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 16, color: cs.onSurfaceVariant),
      ),
      const SizedBox(height: 24),
      FilledButton.icon(onPressed: onAuswahl, icon: const Icon(Icons.playlist_add), label: const Text('Patienten auswählen')),
      if (touren.vorlagen.isNotEmpty) ...[
        const SizedBox(height: 28),
        const Text('Oder eine Stammtour laden:', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        const SizedBox(height: 8),
        for (final v in touren.vorlagen)
          Card(
            child: ListTile(
              leading: const Icon(Icons.bookmark, color: blau),
              title: Text(v.name, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('${v.ids.where((i) => store.finde(i) != null).length} Patienten'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => touren.vorlageLaden(v, store),
            ),
          ),
      ],
    ]);
  }
}

// ---------------------------------------------------------------- Auswahl

/// Patienten nach Ort auswählen. Die Reihenfolge des Antippens ist die Tour.
class TourAuswahlScreen extends StatefulWidget {
  const TourAuswahlScreen({super.key});
  @override
  State<TourAuswahlScreen> createState() => _TourAuswahlScreenState();
}

class _TourAuswahlScreenState extends State<TourAuswahlScreen> {
  String? ort; // null = alle Orte
  String q = '';

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: touren,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final orte = <String, int>{};
        for (final k in store.klienten) {
          orte.update(ortVon(k.adr), (n) => n + 1, ifAbsent: () => 1);
        }
        final ortListe = orte.keys.toList()..sort();
        final ql = q.trim().toLowerCase();
        final liste = store.klienten
            .where((k) => (ort == null || ortVon(k.adr) == ort) && (ql.isEmpty || '${k.kz} ${k.name} ${k.adr}'.toLowerCase().contains(ql)))
            .toList()
          ..sort((a, b) => a.titel.toLowerCase().compareTo(b.titel.toLowerCase()));
        final reihenfolge = touren.klienten(store).map((k) => k.id).toList();
        return Scaffold(
          appBar: AppBar(title: Text('Patienten auswählen (${reihenfolge.length})')),
          body: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: TextField(
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Suchen: Kürzel, Name, Straße'),
                onChanged: (v) => setState(() => q = v),
              ),
            ),
            SizedBox(
              height: 56,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                children: [
                  ChoiceChip(label: Text('Alle (${store.klienten.length})'), selected: ort == null, onSelected: (_) => setState(() => ort = null)),
                  for (final o in ortListe)
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: ChoiceChip(label: Text('$o (${orte[o]})'), selected: ort == o, onSelected: (_) => setState(() => ort = o)),
                    ),
                ],
              ),
            ),
            Expanded(
              child: liste.isEmpty
                  ? const Center(child: Text('Keine Patienten gefunden.'))
                  : ListView.builder(
                      itemCount: liste.length,
                      itemBuilder: (_, i) {
                        final k = liste[i];
                        final nr = reihenfolge.indexOf(k.id) + 1;
                        return ListTile(
                          onTap: () => touren.umschalten(k.id),
                          leading: CircleAvatar(
                            backgroundColor: nr > 0 ? orange : cs.surfaceContainerHighest,
                            foregroundColor: nr > 0 ? Colors.white : cs.onSurfaceVariant,
                            child: nr > 0 ? Text('$nr', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)) : const Icon(Icons.add),
                          ),
                          title: Text(k.titel, style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text(k.adr.isNotEmpty ? k.adr : 'Keine Adresse', maxLines: 1, overflow: TextOverflow.ellipsis),
                          trailing: k.fahrZiel == null && k.adr.isEmpty ? Icon(Icons.warning_amber, color: cs.error) : null,
                        );
                      },
                    ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(onPressed: () => Navigator.pop(context), child: Text('Fertig – ${reihenfolge.length} in der Tour')),
                ),
              ),
            ),
          ]),
        );
      },
    );
  }
}
