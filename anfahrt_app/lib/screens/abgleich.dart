import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../abgleich/abgleich.dart';
import '../abgleich/abgleicher.dart';
import '../abgleich/ablage.dart';
import '../main.dart';
import 'sperre.dart';

String uhrzeit(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// Abgleich mit dem NAS einrichten und verwalten.
class AbgleichScreen extends StatefulWidget {
  const AbgleichScreen({super.key});
  @override
  State<AbgleichScreen> createState() => _AbgleichScreenState();
}

class _AbgleichScreenState extends State<AbgleichScreen> {
  bool formular = false;
  bool arbeitet = false;
  String? fehlerText;
  final host = TextEditingController();
  final benutzer = TextEditingController(text: 'arrivo');
  final passwort = TextEditingController();
  final ordner = TextEditingController(text: 'arrivo');
  bool pwSichtbar = false;

  @override
  void dispose() {
    for (final c in [host, benutzer, passwort, ordner]) {
      c.dispose();
    }
    super.dispose();
  }

  String _text(Object f) => switch (f) {
        AblageFehler(kennung: 'anmeldung') => 'Benutzer oder Passwort falsch.',
        AblageFehler(kennung: 'nicht_erreichbar') => 'Das NAS ist nicht erreichbar. Bist du im Heim-WLAN und stimmt die Adresse?',
        AblageFehler(kennung: 'freigabe') => 'Die Freigabe „${ordner.text.trim()}“ gibt es auf dem NAS nicht. Groß- und Kleinschreibung beachten.',
        AblageFehler(kennung: 'rechte') => 'Der Benutzer darf in der Freigabe „${ordner.text.trim()}“ nicht schreiben. Auf dem NAS bei der Freigabe Lese-/Schreibzugriff geben.',
        AblageFehler(:final text) => text,
        SchluesselFalsch() => 'Auf dem NAS liegen schon Arrivo-Daten mit einem anderen Schlüssel. Übernimm den Schlüssel per QR-Code vom ersten Handy.',
        _ => 'Fehler: $f',
      };

  Future<void> _einrichten(Zugang z, List<int> schluessel) async {
    setState(() {
      arbeitet = true;
      fehlerText = null;
    });
    try {
      await abgleich.einrichten(z, schluessel);
      if (mounted) setState(() => formular = false);
    } catch (f) {
      if (mounted) setState(() => fehlerText = _text(f));
    } finally {
      if (mounted) setState(() => arbeitet = false);
    }
  }

  Future<void> _scannen() async {
    final roh = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const _ScanScreen()));
    if (roh == null) return;
    final r = Abgleich.qrLesen(roh);
    if (r == null) {
      setState(() => fehlerText = 'Das war kein Arrivo-Code.');
      return;
    }
    await _einrichten(r.$1, r.$2);
  }

  Future<void> _qrZeigen() async {
    if (!await identitaetBestaetigen(context, 'QR-Code mit Schlüssel zeigen')) return;
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Weiteres Handy hinzufügen'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.all(10),
            child: QrImageView(data: abgleich.qrInhalt(), size: 250, backgroundColor: Colors.white),
          ),
          const SizedBox(height: 12),
          const Text(
            'Auf dem anderen Handy: Einstellungen → Abgleich mit NAS → „Von anderem Handy übernehmen“ und diesen Code scannen.\n\n'
            'Der Code enthält den Schlüssel und das NAS-Passwort. Nicht fotografieren oder verschicken.',
            style: TextStyle(fontSize: 14),
          ),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fertig'))],
      ),
    );
  }

  Future<void> _entfernen() async {
    final ja = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Abgleich entfernen?'),
        content: const Text('Dieses Handy gleicht dann nicht mehr ab. Deine Klienten bleiben auf dem Handy und auf dem NAS erhalten.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Abbrechen')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Entfernen')),
        ],
      ),
    );
    if (ja == true) await abgleich.entfernen();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: abgleich,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: const Text('Abgleich mit NAS')),
        body: ListView(padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + MediaQuery.paddingOf(context).bottom), children: [
          if (abgleich.eingerichtet) ..._verwalten() else if (formular) ..._formular() else ..._start(),
          if (fehlerText != null)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Card(
                color: Theme.of(context).colorScheme.errorContainer,
                child: Padding(padding: const EdgeInsets.all(14), child: Text(fehlerText!, style: const TextStyle(fontSize: 15))),
              ),
            ),
        ]),
      ),
    );
  }

  List<Widget> _start() {
    final cs = Theme.of(context).colorScheme;
    return [
      const Icon(Icons.sync_lock, size: 64, color: blau),
      const SizedBox(height: 10),
      const Text('Klienten zwischen Handys abgleichen', textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      Text(
        'Arrivo legt neue und geänderte Klienten samt Fotos verschlüsselt auf deinem NAS ab und holt sich, was andere Handys eingestellt haben. '
        'Das passiert von allein, sobald das NAS erreichbar ist. Ohne den Schlüssel kann niemand die Daten lesen, auch nicht auf dem NAS.',
        textAlign: TextAlign.center,
        style: TextStyle(color: cs.onSurfaceVariant, fontSize: 15),
      ),
      const SizedBox(height: 24),
      Card(
        child: ListTile(
          contentPadding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
          leading: const Icon(Icons.dns, color: blau, size: 32),
          title: const Text('Erstes Handy einrichten', style: TextStyle(fontWeight: FontWeight.w700)),
          subtitle: const Text('NAS-Zugang eintragen, Schlüssel wird erzeugt'),
          trailing: const Icon(Icons.chevron_right),
          onTap: arbeitet ? null : () => setState(() => formular = true),
        ),
      ),
      Card(
        child: ListTile(
          contentPadding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
          leading: const Icon(Icons.qr_code_scanner, color: orange, size: 32),
          title: const Text('Von anderem Handy übernehmen', style: TextStyle(fontWeight: FontWeight.w700)),
          subtitle: const Text('QR-Code vom ersten Handy scannen'),
          trailing: arbeitet ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5)) : const Icon(Icons.chevron_right),
          onTap: arbeitet ? null : _scannen,
        ),
      ),
    ];
  }

  List<Widget> _formular() {
    Widget feld(TextEditingController c, String label, {String? hint, bool geheim = false, TextInputType? typ}) => Padding(
          padding: const EdgeInsets.only(top: 14),
          child: TextField(
            controller: c,
            obscureText: geheim && !pwSichtbar,
            keyboardType: typ,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: label,
              hintText: hint,
              suffixIcon: geheim ? IconButton(icon: Icon(pwSichtbar ? Icons.visibility_off : Icons.visibility), onPressed: () => setState(() => pwSichtbar = !pwSichtbar)) : null,
            ),
          ),
        );
    return [
      const Text('NAS-Zugang', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
      const SizedBox(height: 4),
      const Text('Am besten mit einem eigenen Benutzer, der nur die Arrivo-Freigabe sieht und dort lesen und schreiben darf.'),
      feld(host, 'Adresse des NAS', hint: 'z. B. 192.168.178.62', typ: TextInputType.url),
      feld(benutzer, 'Benutzer'),
      feld(passwort, 'Passwort', geheim: true),
      feld(ordner, 'Freigabe', hint: 'z. B. arrivo'),
      const SizedBox(height: 20),
      FilledButton.icon(
        onPressed: arbeitet
            ? null
            : () {
                final h = host.text.trim();
                if (h.isEmpty || benutzer.text.trim().isEmpty || ordner.text.trim().isEmpty) {
                  setState(() => fehlerText = 'Bitte Adresse, Benutzer und Ordner ausfüllen.');
                  return;
                }
                final (adr, port) = h.contains(':') ? (h.split(':').first, int.tryParse(h.split(':').last)) : (h, null);
                _einrichten(
                  Zugang(host: adr, port: port, benutzer: benutzer.text.trim(), passwort: passwort.text, ordner: ordner.text.trim()),
                  Abgleich.neuerSchluessel(),
                );
              },
        icon: arbeitet ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white)) : const Icon(Icons.link),
        label: Text(arbeitet ? 'Verbinde …' : 'Verbinden und einrichten'),
      ),
      TextButton(onPressed: arbeitet ? null : () => setState(() => formular = false), child: const Text('Zurück')),
    ];
  }

  List<Widget> _verwalten() {
    final z = abgleich.zugang!;
    final ok = !abgleich.fehler;
    final status = abgleich.laeuft
        ? 'Gleiche ab …'
        : abgleich.zuletzt == null && abgleich.meldung.isEmpty
            ? 'Noch nicht abgeglichen'
            : ok
                ? 'Zuletzt um ${uhrzeit(abgleich.zuletzt!)} · ${abgleich.meldung}'
                : abgleich.meldung;
    return [
      Card(
        color: ok ? const Color(0xFF1D7A46) : const Color(0xFF8A2A12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            abgleich.laeuft
                ? const SizedBox(width: 36, height: 36, child: CircularProgressIndicator(color: Colors.white))
                : Icon(ok ? Icons.cloud_done : Icons.cloud_off, color: Colors.white, size: 36),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(abgleich.an ? 'Abgleich aktiv' : 'Abgleich pausiert', style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
                Text(status, style: const TextStyle(color: Colors.white, fontSize: 15)),
                if (!ok && abgleich.zuletzt != null)
                  Text('Zuletzt erfolgreich um ${uhrzeit(abgleich.zuletzt!)}', style: const TextStyle(color: Colors.white70, fontSize: 13)),
              ]),
            ),
          ]),
        ),
      ),
      const SizedBox(height: 8),
      FilledButton.icon(
        onPressed: abgleich.laeuft ? null : abgleich.jetzt,
        icon: const Icon(Icons.sync),
        label: const Text('Jetzt abgleichen'),
      ),
      const SizedBox(height: 8),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Automatisch abgleichen'),
        subtitle: const Text('Beim Öffnen, nach Änderungen und alle 5 Minuten'),
        value: abgleich.an,
        onChanged: abgleich.anSchalten,
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.dns),
        title: const Text('NAS'),
        subtitle: Text('${z.benutzer} @ ${z.host}${z.port != z.standardPort ? ':${z.port}' : ''} · Freigabe ${z.ordner} (${z.art.toUpperCase()})'),
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.qr_code_2),
        title: const Text('Weiteres Handy hinzufügen'),
        subtitle: const Text('QR-Code mit dem Schlüssel zeigen'),
        onTap: _qrZeigen,
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.link_off),
        title: const Text('Abgleich auf diesem Handy entfernen'),
        onTap: _entfernen,
      ),
    ];
  }
}

class _ScanScreen extends StatefulWidget {
  const _ScanScreen();
  @override
  State<_ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<_ScanScreen> {
  bool fertig = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('QR-Code scannen')),
      body: Stack(children: [
        MobileScanner(
          onDetect: (c) {
            final v = c.barcodes.map((b) => b.rawValue).nonNulls.firstOrNull;
            if (v == null || fertig) return;
            fertig = true;
            Navigator.pop(context, v);
          },
        ),
        const Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Card(
              child: Padding(
                padding: EdgeInsets.all(14),
                child: Text('Auf dem ersten Handy: Einstellungen → Abgleich mit NAS → „Weiteres Handy hinzufügen“', textAlign: TextAlign.center),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
