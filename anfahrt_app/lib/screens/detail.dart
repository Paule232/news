import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../geo.dart';
import '../main.dart';
import '../model.dart';
import 'bearbeiten.dart';
import 'navigation.dart';
import 'sperre.dart';
import '../standort.dart';

Future<void> extern(BuildContext context, Uri u) async {
  final ok = await launchUrl(u, mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Google Maps konnte nicht geöffnet werden.')));
  }
}

class DetailScreen extends StatefulWidget {
  const DetailScreen({super.key, required this.id});
  final String id;
  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  bool codeSichtbar = false;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final k = store.finde(widget.id);
        if (k == null) return const Scaffold();
        return _seite(context, k);
      },
    );
  }

  Widget _seite(BuildContext context, Klient k) {
    final cs = Theme.of(context).colorScheme;
    final abstand = k.park != null && k.ein != null ? meter(k.park!, k.ein!) : null;
    return Scaffold(
      appBar: AppBar(
        title: Text('${k.titel}  ${k.name.isNotEmpty ? k.kz : ''}'),
        actions: [
          IconButton(
            tooltip: 'Bearbeiten',
            icon: const Icon(Icons.edit),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => BearbeitenScreen(original: k))),
          ),
          PopupMenuButton<String>(
            onSelected: (v) => _entfernen(context, k),
            itemBuilder: (_) => const [PopupMenuItem(value: 'del', child: Text('Klient entfernen'))],
          ),
        ],
      ),
      body: ListView(padding: EdgeInsets.only(bottom: 32 + MediaQuery.paddingOf(context).bottom), children: [
        _Galerie(k.fotos),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (k.adr.isNotEmpty) Text(k.adr, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 15)),
            const SizedBox(height: 12),
            FilledButton.icon(
              icon: const Icon(Icons.navigation),
              label: Text(k.park != null
                  ? 'Navigation zum Parkplatz'
                  : k.ein != null
                      ? 'Navigation zum Eingang'
                      : 'Navigation zur Adresse'),
              style: k.park == null && k.ein != null ? FilledButton.styleFrom(backgroundColor: orange) : null,
              onPressed: (k.fahrZiel == null && k.adr.isEmpty)
                  ? null
                  : () => Navigator.push(context, MaterialPageRoute(builder: (_) => NavigationScreen(klient: k))),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.map_outlined),
              label: const Text('Stattdessen mit Google Maps fahren'),
              style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: (k.fahrZiel == null && k.adr.isEmpty)
                  ? null
                  : () => extern(context, (k.fahrZiel ?? k.adrPunkt) != null ? gmFahren((k.fahrZiel ?? k.adrPunkt)!) : gmAdresse(k.adr)),
            ),
            if (k.fehlt.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text('Noch nicht erfasst: ${k.fehlt.join(', ')}. Beim nächsten Besuch ergänzen.',
                  style: TextStyle(color: cs.error, fontWeight: FontWeight.w600)),
            ],
            const SizedBox(height: 20),
            _Stufe(
              farbe: blau,
              zeichen: const Text('P', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 19)),
              titel: 'Parkplatz',
              punkt: k.park,
              bild: k.fotoVom('Parkplatz'),
              text: k.parkNote,
              linie: true,
              onFoto: () => _fotoMenue(context, k, 'park'),
            ),
            _Stufe(
              farbe: orange,
              hohl: true,
              zeichen: const Icon(Icons.directions_walk, color: orange),
              titel: 'Zu Fuß zum Eingang',
              unter: k.pfad.length >= 2
                  ? 'Weg aufgezeichnet: ${strecke(k.pfadLaenge)}, ${k.stationen.length} ${k.stationen.length == 1 ? 'Fotostelle' : 'Fotostellen'}'
                  : abstand != null
                      ? 'ca. ${strecke(abstand)} Luftlinie, Weg noch nicht aufgezeichnet'
                      : null,
              text: k.weg.isEmpty && k.pfad.length < 2 ? 'Kein Weg beschrieben' : k.weg,
              bild: k.stationen.isEmpty ? k.fotoVom('Weg') : null,
              extra: k.stationen.isEmpty ? null : _stationen(context, k.stationen),
              gedimmt: k.weg.isEmpty,
              linie: true,
              gestrichelt: true,
              onFoto: () => _fotoMenue(context, k, 'weg'),
            ),
            _Stufe(
              farbe: orange,
              zeichen: const Icon(Icons.door_front_door, color: Colors.white),
              titel: 'Eingang',
              punkt: k.ein,
              bild: k.fotoVom('Eingang'),
              extra: _fakten(k),
              onFoto: () => _fotoMenue(context, k, 'ein'),
            ),
          ]),
        ),
        if (k.schl.isNotEmpty || k.code.isNotEmpty)
          _Block('Schlüssel', [
            if (k.schl.isNotEmpty) Text(k.schl, style: const TextStyle(fontSize: 16)),
            if (k.code.isNotEmpty)
              Row(children: [
                Text(codeSichtbar ? k.code : '••••', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: 3)),
                const SizedBox(width: 12),
                TextButton(onPressed: () => setState(() => codeSichtbar = !codeSichtbar), child: Text(codeSichtbar ? 'Verbergen' : 'Code zeigen')),
              ]),
          ]),
        if (k.hin.isNotEmpty) _Block('Gut zu wissen', [Text(k.hin, style: const TextStyle(fontSize: 16))]),
      ]),
    );
  }

  Widget _stationen(BuildContext context, List<Foto> st) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Column(children: [
          for (final (i, f) in st.indexed)
            InkWell(
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => FotoGross(fotos: st, start: i))),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.file(store.fotoDatei(f), width: 84, height: 64, fit: BoxFit.cover, cacheWidth: 252,
                        errorBuilder: (_, _, _) => const SizedBox(width: 84, height: 64)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text('${i + 1}. ${f.notiz.isNotEmpty ? f.notiz : 'Fotostelle'}', style: const TextStyle(fontSize: 15))),
                ]),
              ),
            ),
        ]),
      );

  Widget? _fakten(Klient k) {
    final f = [('Klingel', k.klingel), ('Etage', k.etage), ('Aufzug', k.aufzug)].where((e) => e.$2.isNotEmpty).toList();
    if (f.isEmpty) return null;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(spacing: 8, runSpacing: 8, children: [
        for (final (l, v) in f)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: orange.withValues(alpha: .12), borderRadius: BorderRadius.circular(10)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(l, style: const TextStyle(fontSize: 12)),
              Text(v, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            ]),
          ),
      ]),
    );
  }

  /// Antippen einer Station (Parkplatz, Fußweg, Eingang): passende Fotos ergänzen.
  Future<void> _fotoMenue(BuildContext context, Klient k, String stufe) async {
    final arten = switch (stufe) {
      'park' => [('Parkplatz', 'Foto vom Parkplatz', Icons.local_parking)],
      'weg' => [('Weg', 'Foto vom Weg (mit Hinweis)', Icons.directions_walk)],
      _ => [
          ('Eingang', 'Foto vom Eingang', Icons.door_front_door),
          ('Klingel', 'Foto der Klingel', Icons.doorbell),
          ('Hausansicht', 'Hausansicht', Icons.home),
        ],
    };
    final wahl = await showModalBottomSheet<(String, ImageSource)>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final (typ, text, icon) in arten) ...[
            ListTile(
              leading: Icon(icon),
              title: Text(text),
              subtitle: const Text('Jetzt fotografieren'),
              onTap: () => Navigator.pop(ctx, (typ, ImageSource.camera)),
            ),
          ],
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: Text('${arten.first.$2} aus der Galerie'),
            onTap: () => Navigator.pop(ctx, (arten.first.$1, ImageSource.gallery)),
          ),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: Text(stufe == 'weg' ? 'Weg aufzeichnen oder beschreiben' : 'Punkt setzen oder Angaben ändern'),
            onTap: () {
              Navigator.pop(ctx);
              Navigator.push(context, MaterialPageRoute(builder: (_) => BearbeitenScreen(original: k)));
            },
          ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (wahl == null || !context.mounted) return;
    final (typ, quelle) = wahl;
    final x = await ImagePicker().pickImage(source: quelle, maxWidth: 1800, maxHeight: 1800, imageQuality: 80);
    if (x == null || !context.mounted) return;

    var notiz = '';
    LatLng? punkt;
    if (typ == 'Weg') {
      final c = TextEditingController();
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
            TextButton(onPressed: () => Navigator.pop(ctx, ''), child: const Text('Ohne Hinweis')),
            TextButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Übernehmen')),
          ],
        ),
      );
      notiz = n ?? '';
      // Vor Ort aufgenommen? Dann wird das Foto eine Fotostelle auf dem Weg.
      if (quelle == ImageSource.camera) {
        try {
          final h = await hierStehe().timeout(const Duration(seconds: 8));
          final nah = [?k.park, ?k.ein, ...k.pfad].any((p) => meter(p, h.punkt) < 40);
          if (nah && h.genauigkeit < 30) punkt = h.punkt;
        } catch (_) {}
      }
    }
    final f = await store.fotoUebernehmen(x.path, typ, punkt: punkt);
    f.notiz = notiz;
    final neu = (store.finde(k.id) ?? k).kopie()..fotos.add(f);
    await store.speichern(neu);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(punkt != null ? 'Fotostelle auf dem Weg gespeichert.' : 'Foto gespeichert.'),
      ));
    }
  }

  Future<void> _entfernen(BuildContext context, Klient k) async {
    final ja = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${k.titel} entfernen?'),
        content: const Text('Der Klient wird mit Parkplatz, Weg und allen Fotos von diesem Handy gelöscht.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Abbrechen')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Entfernen'),
          ),
        ],
      ),
    );
    if (ja != true || !context.mounted) return;
    if (!await identitaetBestaetigen(context, '${k.titel} entfernen')) return;
    if (!context.mounted) return;
    final index = store.klienten.indexOf(k);
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    await store.entfernen(k);
    var rueckgaengig = false;
    final c = messenger.showSnackBar(SnackBar(
      content: Text('${k.titel} entfernt.'),
      duration: const Duration(seconds: 6),
      action: SnackBarAction(label: 'Rückgängig', onPressed: () {
        rueckgaengig = true;
        store.wiederherstellen(k, index);
      }),
    ));
    await c.closed;
    if (!rueckgaengig) await store.fotosLoeschen(k);
  }
}

class _Stufe extends StatelessWidget {
  const _Stufe({
    required this.farbe,
    required this.zeichen,
    required this.titel,
    this.punkt,
    this.bild,
    this.text = '',
    this.unter,
    this.extra,
    this.linie = false,
    this.gestrichelt = false,
    this.hohl = false,
    this.gedimmt = false,
    this.onFoto,
  });
  final VoidCallback? onFoto;
  final Color farbe;
  final Widget zeichen;
  final String titel, text;
  final String? unter;
  final LatLng? punkt;
  final Foto? bild;
  final Widget? extra;
  final bool linie, gestrichelt, hohl, gedimmt;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final istPunkt = titel != 'Zu Fuß zum Eingang';
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          width: 44,
          child: Column(children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: hohl ? null : farbe,
                border: hohl ? Border.all(color: farbe, width: 2) : null,
                borderRadius: BorderRadius.circular(12),
              ),
              child: zeichen,
            ),
            if (linie)
              Expanded(
                child: CustomPaint(painter: _Linie(gestrichelt ? orange : cs.outlineVariant, gestrichelt), child: const SizedBox(width: 44)),
              ),
          ]),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              InkWell(
                onTap: onFoto,
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(width: double.infinity, child: Text(titel, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
              ),
              if (unter != null) Text(unter!, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
              if (istPunkt && punkt == null)
                Text('Noch nicht gesetzt', style: TextStyle(color: cs.error, fontWeight: FontWeight.w600)),
              if (punkt != null) Text(koord(punkt!), style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
              if (text.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(text, style: TextStyle(fontSize: 15, color: gedimmt ? cs.onSurfaceVariant : null)),
                ),
              ?extra,
              if (bild != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: GestureDetector(
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => FotoGross(fotos: [bild!]))),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.file(store.fotoDatei(bild!), height: 150, width: double.infinity, fit: BoxFit.cover, cacheWidth: 900,
                          errorBuilder: (_, _, _) => const SizedBox.shrink()),
                    ),
                  ),
                ),
              Wrap(spacing: 4, children: [
                if (onFoto != null) TextButton.icon(onPressed: onFoto, icon: const Icon(Icons.add_a_photo_outlined, size: 18), label: const Text('Foto')),
                if (punkt != null) ...[
                  TextButton(onPressed: () => extern(context, gmSatellit(punkt!)), child: const Text('Satellitenbild')),
                  TextButton(onPressed: () => extern(context, gmStreetView(punkt!)), child: const Text('Street View')),
                ],
              ]),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _Linie extends CustomPainter {
  _Linie(this.farbe, this.gestrichelt);
  final Color farbe;
  final bool gestrichelt;
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()
      ..color = farbe
      ..strokeWidth = 3;
    final x = s.width / 2;
    if (!gestrichelt) {
      c.drawLine(Offset(x, 4), Offset(x, s.height - 4), p);
      return;
    }
    for (double y = 4; y < s.height - 4; y += 12) {
      c.drawLine(Offset(x, y), Offset(x, (y + 7).clamp(0, s.height - 4)), p);
    }
  }

  @override
  bool shouldRepaint(_Linie o) => o.farbe != farbe;
}

class _Block extends StatelessWidget {
  const _Block(this.titel, this.kinder);
  final String titel;
  final List<Widget> kinder;
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(border: Border(top: BorderSide(color: Theme.of(context).colorScheme.surfaceContainerHighest, width: 8))),
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(titel, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        ...kinder,
      ]),
    );
  }
}

/// Fotos zum Durchwischen; Antippen öffnet sie groß.
class _Galerie extends StatefulWidget {
  const _Galerie(this.fotos);
  final List<Foto> fotos;
  @override
  State<_Galerie> createState() => _GalerieState();
}

class _GalerieState extends State<_Galerie> {
  int seite = 0;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (widget.fotos.isEmpty) {
      return Container(
        color: cs.surfaceContainerHighest,
        padding: const EdgeInsets.all(28),
        child: Text('Noch keine Fotos. Beim nächsten Besuch Hausansicht, Weg und Eingang fotografieren.',
            textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant)),
      );
    }
    return AspectRatio(
      aspectRatio: 4 / 3,
      child: Stack(children: [
        PageView(
          onPageChanged: (i) => setState(() => seite = i),
          children: [
            for (final f in widget.fotos)
              GestureDetector(
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => FotoGross(fotos: widget.fotos, start: seite))),
                child: Image.file(store.fotoDatei(f), fit: BoxFit.cover, cacheWidth: 1200,
                    errorBuilder: (_, _, _) => const Center(child: Icon(Icons.broken_image))),
              ),
          ],
        ),
        Positioned(
          left: 12,
          bottom: 12,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: Colors.black.withValues(alpha: .65), borderRadius: BorderRadius.circular(8)),
            child: Text('${widget.fotos[seite.clamp(0, widget.fotos.length - 1)].typ} · ${seite + 1}/${widget.fotos.length}',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
          ),
        ),
      ]),
    );
  }
}

class FotoGross extends StatelessWidget {
  const FotoGross({super.key, required this.fotos, this.start = 0});
  final List<Foto> fotos;
  final int start;
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
      body: PageView(
        controller: PageController(initialPage: start),
        children: [
          for (final f in fotos)
            Stack(children: [
              Positioned.fill(child: InteractiveViewer(maxScale: 5, child: Image.file(store.fotoDatei(f), fit: BoxFit.contain))),
              Positioned(
                left: 16,
                bottom: 24,
                right: 16,
                child: Text(f.notiz.isNotEmpty ? f.notiz : f.typ, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700, shadows: [Shadow(blurRadius: 6)])),
              ),
            ]),
        ],
      ),
    );
  }
}
