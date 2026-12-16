import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../model.dart';
import 'abgleich.dart';
import 'bearbeiten.dart';
import 'zeit.dart';
import 'detail.dart';
import 'sperre.dart';
import 'tour.dart';
import '../sicherheit.dart';

class ListeScreen extends StatefulWidget {
  const ListeScreen({super.key});
  @override
  State<ListeScreen> createState() => _ListeScreenState();
}

class _ListeScreenState extends State<ListeScreen> {
  String q = '';
  String filter = 'alle';

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([store, touren]),
      builder: (context, _) {
        final ql = q.trim().toLowerCase();
        final liste = store.klienten.where((k) {
          final passt = filter == 'alle' || (filter == 'neu' && k.neu) || (filter == 'offen' && k.fehlt.isNotEmpty);
          return passt && (ql.isEmpty || '${k.kz} ${k.name} ${k.adr}'.toLowerCase().contains(ql));
        }).toList();
        return Scaffold(
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BearbeitenScreen())),
            icon: const Icon(Icons.add),
            label: const Text('Neuer Klient'),
          ),
          body: CustomScrollView(slivers: [
            const _Kopf(),
            if (store.klienten.isEmpty)
              SliverPadding(
                padding: EdgeInsets.only(bottom: 88 + MediaQuery.paddingOf(context).bottom),
                sliver: const SliverToBoxAdapter(child: _Leer()),
              )
            else
              SliverPadding(
                padding: EdgeInsets.fromLTRB(16, 12, 16, 96 + MediaQuery.paddingOf(context).bottom),
                sliver: SliverList.list(children: [
                  const UpdateKarte(),
                  const DienstKarte(),
                  const _TourKarte(),
                  const SizedBox(height: 12),
                  TextField(
                    decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Suchen: Kürzel, Name, Straße'),
                    onChanged: (v) => setState(() => q = v),
                  ),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, children: [
                    for (final (k, l) in [('alle', 'Alle'), ('neu', 'Neu'), ('offen', 'Unvollständig')])
                      ChoiceChip(label: Text(l), selected: filter == k, onSelected: (_) => setState(() => filter = k)),
                  ]),
                  const SizedBox(height: 4),
                  if (liste.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Text('Nichts gefunden.')),
                  for (final k in liste) _Zeile(k),
                ]),
              ),
          ]),
        );
      },
    );
  }
}

/// Einstieg in den Tourenplaner, zeigt den Stand der Tour.
class _TourKarte extends StatelessWidget {
  const _TourKarte();
  @override
  Widget build(BuildContext context) {
    final l = touren.klienten(store);
    final (nr, gesamt) = touren.stand(store);
    final aktuell = touren.aktueller(store);
    final (titel, unter) = l.isEmpty
        ? ('Tour planen', 'Patienten für morgen in Reihenfolge bringen')
        : !touren.laeuft
            ? ('Tour starten', '$gesamt ${gesamt == 1 ? 'Patient' : 'Patienten'} geplant · als Erstes ${l.first.titel}')
            : aktuell == null
                ? ('Tour erledigt', 'Alle $gesamt Patienten geschafft')
                : ('Tour fortsetzen', 'Als Nächstes $nr/$gesamt: ${aktuell.titel}');
    return Material(
      color: touren.laeuft && aktuell != null ? orange : nachtblau,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TourScreen())),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Row(children: [
            const Icon(Icons.route, color: Colors.white, size: 34),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(titel, style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
                Text(unter, style: const TextStyle(color: Colors.white70, fontSize: 14), maxLines: 1, overflow: TextOverflow.ellipsis),
              ]),
            ),
            const Icon(Icons.chevron_right, color: Colors.white),
          ]),
        ),
      ),
    );
  }
}

/// Kopfbereich mit dem Abendbild und dem Arrivo-Logo.
class _Kopf extends StatelessWidget {
  const _Kopf();
  @override
  Widget build(BuildContext context) {
    return SliverAppBar(
      pinned: true,
      expandedHeight: 240,
      backgroundColor: nachtblau,
      foregroundColor: Colors.white,
      actions: [
        IconButton(
          tooltip: 'Einstellungen',
          icon: const Icon(Icons.settings),
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const EinstellungenScreen())),
        ),
      ],
      flexibleSpace: FlexibleSpaceBar(
        titlePadding: const EdgeInsetsDirectional.only(start: 16, bottom: 14),
        title: Row(mainAxisSize: MainAxisSize.min, children: [
          Image.asset('assets/bilder/logo.png', width: 30, height: 30),
          const SizedBox(width: 8),
          const Text('Arrivo', style: TextStyle(fontWeight: FontWeight.w800, color: Colors.white, fontSize: 22)),
        ]),
        background: Stack(fit: StackFit.expand, children: [
          Image.asset('assets/bilder/hintergrund.jpg', fit: BoxFit.cover, alignment: const Alignment(0.35, 0.5)),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x660B2C79), Colors.transparent, Color(0xAA06143A)],
                stops: [0, .45, 1],
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Zeile extends StatelessWidget {
  const _Zeile(this.k);
  final Klient k;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget check(bool ok, String text) => Text('${ok ? '✓' : '!'} $text',
        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ok ? Colors.green.shade700 : cs.error));
    final titelBild = k.fotosVom(['Hausansicht', 'Eingang']).followedBy(k.fotos).firstOrNull;
    return InkWell(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => DetailScreen(id: k.id))),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: cs.outlineVariant))),
        child: Row(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 56,
              height: 56,
              child: titelBild != null
                  ? Image.file(store.fotoDatei(titelBild), fit: BoxFit.cover, cacheWidth: 168, errorBuilder: (_, _, _) => _kz(cs))
                  : _kz(cs),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(child: Text('${k.titel}  ${k.name.isNotEmpty ? k.kz : ''}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700), overflow: TextOverflow.ellipsis)),
                if (k.neu)
                  Container(
                    margin: const EdgeInsets.only(left: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                    decoration: BoxDecoration(color: orange, borderRadius: BorderRadius.circular(6)),
                    child: const Text('Neu', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
                  ),
              ]),
              if (k.adr.isNotEmpty) Text(k.adr, style: TextStyle(color: cs.onSurfaceVariant), overflow: TextOverflow.ellipsis),
              const SizedBox(height: 2),
              Wrap(spacing: 12, children: [
                check(k.park != null, 'Parkplatz'),
                check(k.ein != null, 'Eingang'),
                check(k.fotos.isNotEmpty, '${k.fotos.length} ${k.fotos.length == 1 ? 'Foto' : 'Fotos'}'),
              ]),
            ]),
          ),
          Icon(Icons.chevron_right, color: cs.onSurfaceVariant),
        ]),
      ),
    );
  }

  Widget _kz(ColorScheme cs) => Container(
        color: cs.surfaceContainerHighest,
        alignment: Alignment.center,
        child: Text(k.kz, style: const TextStyle(fontWeight: FontWeight.w800)),
      );
}

class _Leer extends StatelessWidget {
  const _Leer();
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget schritt(String z, Color c, String t, String s) => Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(10)),
              child: Text(z, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                Text(s, style: TextStyle(color: cs.onSurfaceVariant)),
              ]),
            ),
          ]),
        );
    return Padding(padding: const EdgeInsets.all(24), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(Sicherheit.name.isNotEmpty ? 'Hallo ${Sicherheit.name}, los geht’s.' : 'Bis vor die Tür.', style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800, height: 1.1)),
      const SizedBox(height: 8),
      Text('Beim ersten Besuch einmal festhalten, wo man parkt und wie man reinkommt. Beim nächsten Mal führt dich die App bis vor die Tür.',
          style: TextStyle(fontSize: 16, color: cs.onSurfaceVariant)),
      const SizedBox(height: 28),
      schritt('P', blau, 'Parkplatz setzen', 'Vor Ort auf „Hier stehe ich“ tippen'),
      schritt('E', orange, 'Eingang setzen', 'Die richtige Tür, nicht die Hausnummer'),
      schritt('◉', blau, 'Fotos machen', 'Haus, Weg, Tür, Klingel'),
      schritt('→', orange, 'Hinfahren', 'Navigation zum Parkplatz, dann zu Fuß bis zur Tür'),
      const SizedBox(height: 8),
      Text('Alle Daten bleiben nur auf diesem Handy, geschützt mit deiner PIN.',
          style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
    ]));
  }
}
