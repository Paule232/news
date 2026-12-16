import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../model.dart';
import 'detail.dart' show FotoGross;

/// Fotos einer Station (z. B. alle Weg-Fotos) in Reihenfolge bringen,
/// Hinweise ändern und einzelne Fotos löschen.
class FotosOrdnenScreen extends StatefulWidget {
  const FotosOrdnenScreen({super.key, required this.klientId, required this.typen, required this.titel});
  final String klientId;
  final List<String> typen;
  final String titel;
  @override
  State<FotosOrdnenScreen> createState() => _FotosOrdnenScreenState();
}

class _FotosOrdnenScreenState extends State<FotosOrdnenScreen> {
  late Klient k = store.finde(widget.klientId)!.kopie();
  late List<Foto> liste = k.fotosVom(widget.typen).toList();
  bool geaendert = false;

  Future<void> _speichern() async {
    final weg = k.fotos.where((f) => widget.typen.contains(f.typ) && !liste.contains(f)).toList();
    k.fotos.removeWhere(weg.contains);
    k.fotosOrdnen(widget.typen, liste);
    await store.speichern(k);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _notiz(Foto f) async {
    final c = TextEditingController(text: f.notiz);
    final n = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hinweis zum Foto'),
        content: TextField(
          controller: c,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'z. B. Hier links durch das Tor'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Abbrechen')),
          TextButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Übernehmen')),
        ],
      ),
    );
    if (n == null) return;
    setState(() {
      f.notiz = n;
      geaendert = true;
    });
  }

  Future<void> _loeschen(Foto f) async {
    final ja = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Foto löschen?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Abbrechen')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Löschen')),
        ],
      ),
    );
    if (ja == true) {
      setState(() {
        liste.remove(f);
        geaendert = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !geaendert,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final weg = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Änderungen verwerfen?'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Weiter bearbeiten')),
              TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Verwerfen')),
            ],
          ),
        );
        if (weg == true && context.mounted) Navigator.pop(context);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.titel),
          actions: [TextButton(onPressed: geaendert ? _speichern : null, child: const Text('Speichern', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)))],
        ),
        body: liste.isEmpty
            ? const Center(child: Text('Keine Fotos.'))
            : Column(children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: Text('Zum Verschieben das Foto gedrückt halten und ziehen. In dieser Reihenfolge zeigt Arrivo die Fotos unterwegs.',
                      style: TextStyle(color: cs.onSurfaceVariant)),
                ),
                Expanded(
                  child: ReorderableListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                    itemCount: liste.length,
                    onReorderItem: (alt, neu) => setState(() {
                      liste.insert(neu, liste.removeAt(alt));
                      geaendert = true;
                    }),
                    itemBuilder: (context, i) {
                      final f = liste[i];
                      return Card(
                        key: ValueKey(f.datei),
                        margin: const EdgeInsets.only(bottom: 8),
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Row(children: [
                            CircleAvatar(radius: 14, backgroundColor: orange, child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800))),
                            const SizedBox(width: 8),
                            GestureDetector(
                              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => FotoGross(fotos: liste, start: i))),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.file(store.fotoDatei(f), width: 96, height: 72, fit: BoxFit.cover, cacheWidth: 288,
                                    errorBuilder: (_, _, _) => const SizedBox(width: 96, height: 72)),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: InkWell(
                                onTap: () => _notiz(f),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(f.notiz.isNotEmpty ? f.notiz : (widget.typen.length > 1 ? f.typ : 'Hinweis eintragen …'),
                                      style: TextStyle(fontSize: 15, color: f.notiz.isEmpty && widget.typen.length == 1 ? cs.onSurfaceVariant : cs.onSurface),
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis),
                                  if (f.istStation)
                                    Text('Fotostelle mit Standort', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                                ]),
                              ),
                            ),
                            IconButton(onPressed: () => _loeschen(f), icon: const Icon(Icons.delete_outline), tooltip: 'Foto löschen'),
                          ]),
                        ),
                      );
                    },
                  ),
                ),
              ]),
      ),
    );
  }
}
