import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../sicherheit.dart';
import 'abgleich.dart';
import 'liste.dart';

const _verlauf = BoxDecoration(
  gradient: LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF011675), Color(0xFF17239F), Color(0xFF091987)],
  ),
);
const _hell = Color(0xFFFFD6A8);

/// Weiter zur App nach erfolgreicher Anmeldung.
void zurApp(BuildContext context) {
  Navigator.of(context).pushAndRemoveUntil(
    PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 400),
      pageBuilder: (_, _, _) => const ListeScreen(),
      transitionsBuilder: (_, a, _, k) => FadeTransition(opacity: a, child: k),
    ),
    (_) => false,
  );
}

// ---------------------------------------------------------------- Ziffernfeld

class PinFeld extends StatelessWidget {
  const PinFeld({super.key, required this.laenge, required this.max, required this.onZiffer, required this.onLoeschen, this.onFinger, this.fehler = false});
  final int laenge, max;
  final ValueChanged<String> onZiffer;
  final VoidCallback onLoeschen;
  final VoidCallback? onFinger;
  final bool fehler;

  @override
  Widget build(BuildContext context) {
    Widget taste(Widget kind, VoidCallback? tap, {String? label}) => Semantics(
          button: true,
          label: label,
          child: InkResponse(
            onTap: tap == null
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    tap();
                  },
            radius: 40,
            child: SizedBox(width: 78, height: 70, child: Center(child: kind)),
          ),
        );
    Widget ziffer(String z) => taste(Text(z, style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w600)), () => onZiffer(z), label: z);
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < max; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            margin: const EdgeInsets.symmetric(horizontal: 8),
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i < laenge ? (fehler ? const Color(0xFFFF6B5B) : _hell) : Colors.transparent,
              border: Border.all(color: fehler ? const Color(0xFFFF6B5B) : Colors.white70, width: 2),
            ),
          ),
      ]),
      const SizedBox(height: 26),
      for (final reihe in [
        ['1', '2', '3'],
        ['4', '5', '6'],
        ['7', '8', '9'],
      ])
        Row(mainAxisSize: MainAxisSize.min, children: [for (final z in reihe) ziffer(z)]),
      Row(mainAxisSize: MainAxisSize.min, children: [
        onFinger != null
            ? taste(const Icon(Icons.fingerprint, color: _hell, size: 40), onFinger, label: 'Fingerabdruck')
            : const SizedBox(width: 78, height: 70),
        ziffer('0'),
        taste(const Icon(Icons.backspace_outlined, color: Colors.white, size: 28), laenge > 0 ? onLoeschen : null, label: 'Löschen'),
      ]),
    ]);
  }
}

// ---------------------------------------------------------------- Ersteinrichtung

class EinrichtungScreen extends StatefulWidget {
  const EinrichtungScreen({super.key});
  @override
  State<EinrichtungScreen> createState() => _EinrichtungScreenState();
}

class _EinrichtungScreenState extends State<EinrichtungScreen> {
  int schritt = 0; // 0 Name, 1 PIN, 2 PIN wiederholen, 3 Fingerabdruck
  final nameC = TextEditingController();
  String pin = '', pin2 = '';
  bool fehler = false;
  bool? bioDa;
  bool bioOk = false;
  bool arbeitet = false;
  static const pinLaenge = Sicherheit.neuePinLaenge;

  @override
  void initState() {
    super.initState();
    Sicherheit.biometrieVerfuegbar().then((v) => setState(() => bioDa = v));
  }

  @override
  void dispose() {
    nameC.dispose();
    super.dispose();
  }

  void _ziffer(String z) {
    setState(() {
      fehler = false;
      if (schritt == 1 && pin.length < pinLaenge) pin += z;
      if (schritt == 2 && pin2.length < pinLaenge) pin2 += z;
    });
    if (schritt == 1 && pin.length == pinLaenge) {
      Future.delayed(const Duration(milliseconds: 180), () => setState(() => schritt = 2));
    } else if (schritt == 2 && pin2.length == pinLaenge) {
      if (pin2 == pin) {
        Future.delayed(const Duration(milliseconds: 180), () => setState(() => schritt = 3));
      } else {
        HapticFeedback.heavyImpact();
        setState(() => fehler = true);
        Future.delayed(const Duration(milliseconds: 700), () {
          if (mounted) {
            setState(() {
              pin = '';
              pin2 = '';
              fehler = false;
              schritt = 1;
            });
          }
        });
      }
    }
  }

  Future<void> _finger() async {
    final ok = await Sicherheit.biometriePruefen('Fingerabdruck für Arrivo bestätigen');
    if (!mounted) return;
    setState(() => bioOk = ok);
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Hat nicht geklappt. Bitte nochmal versuchen.')));
    }
  }

  Future<void> _fertig() async {
    setState(() => arbeitet = true);
    await Sicherheit.einrichten(neuerName: nameC.text, pin: pin, mitBiometrie: bioOk);
    if (mounted) zurApp(context);
  }

  @override
  Widget build(BuildContext context) {
    const weiss = TextStyle(color: Colors.white);
    final Widget inhalt;
    switch (schritt) {
      case 0:
        inhalt = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Willkommen bei Arrivo', style: TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800, height: 1.1)),
          const SizedBox(height: 10),
          Text('Bevor es losgeht, schützen wir deine Daten mit einer PIN und deinem Fingerabdruck. Wie heißt du?',
              style: weiss.copyWith(fontSize: 16, color: Colors.white70)),
          const SizedBox(height: 24),
          TextField(
            controller: nameC,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            style: const TextStyle(color: Colors.white, fontSize: 20),
            cursorColor: _hell,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) {
              if (nameC.text.trim().isNotEmpty) setState(() => schritt = 1);
            },
            decoration: const InputDecoration(
              labelText: 'Dein Vorname',
              labelStyle: TextStyle(color: Colors.white70),
              enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: Colors.white38)),
              focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: _hell, width: 2)),
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: orange, foregroundColor: Colors.white, disabledBackgroundColor: Colors.white24, disabledForegroundColor: Colors.white60),
            onPressed: nameC.text.trim().isEmpty ? null : () => setState(() => schritt = 1),
            child: const Text('Weiter'),
          ),
        ]);
      case 1:
      case 2:
        inhalt = Column(children: [
          Text(schritt == 1 ? 'Hallo ${nameC.text.trim()}!' : 'PIN wiederholen', style: weiss.copyWith(fontSize: 28, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(
            fehler ? 'Die PINs stimmen nicht überein. Nochmal von vorn.' : (schritt == 1 ? 'Lege eine 4-stellige PIN fest.' : 'Gib die PIN zur Sicherheit noch einmal ein.'),
            textAlign: TextAlign.center,
            style: weiss.copyWith(fontSize: 16, color: fehler ? const Color(0xFFFF9A8C) : Colors.white70),
          ),
          const SizedBox(height: 32),
          PinFeld(
            laenge: schritt == 1 ? pin.length : pin2.length,
            max: pinLaenge,
            fehler: fehler,
            onZiffer: _ziffer,
            onLoeschen: () => setState(() {
              if (schritt == 1) pin = pin.substring(0, pin.length - 1);
              if (schritt == 2) pin2 = pin2.substring(0, pin2.length - 1);
            }),
          ),
        ]);
      default:
        final da = bioDa == true;
        inhalt = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Icon(bioOk ? Icons.verified_user : Icons.fingerprint, size: 96, color: bioOk ? const Color(0xFF7BE0A4) : _hell),
          const SizedBox(height: 16),
          Text(
            bioOk ? 'Alles eingerichtet' : (da ? 'Fingerabdruck einrichten' : 'Kein Fingerabdruck möglich'),
            textAlign: TextAlign.center,
            style: weiss.copyWith(fontSize: 28, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          Text(
            bioOk
                ? 'Ab jetzt öffnest du Arrivo mit deinem Finger. Die PIN geht immer als Ersatz.'
                : da
                    ? 'Damit öffnest du Arrivo am schnellsten. Leg deinen Finger auf den Sensor, wenn du dazu aufgefordert wirst.'
                    : 'Auf diesem Handy ist kein Fingerabdruck hinterlegt. Du kannst ihn später in den Android-Einstellungen anlegen und dann in Arrivo einschalten. Bis dahin schützt die PIN.',
            textAlign: TextAlign.center,
            style: weiss.copyWith(fontSize: 16, color: Colors.white70),
          ),
          const SizedBox(height: 28),
          if (da && !bioOk)
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: orange, foregroundColor: Colors.white, disabledBackgroundColor: Colors.white24, disabledForegroundColor: Colors.white60),
              onPressed: _finger,
              icon: const Icon(Icons.fingerprint),
              label: const Text('Fingerabdruck bestätigen'),
            )
          else
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: orange, foregroundColor: Colors.white, disabledBackgroundColor: Colors.white24, disabledForegroundColor: Colors.white60),
              onPressed: arbeitet || bioDa == null ? null : _fertig,
              child: const Text('Los geht’s'),
            ),
        ]);
    }

    return PopScope(
      canPop: schritt == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && schritt > 0 && !bioOk) {
          setState(() {
            schritt = schritt == 3 ? 1 : schritt - 1;
            pin = '';
            pin2 = '';
          });
        }
      },
      child: Scaffold(
        body: DecoratedBox(
          decoration: _verlauf,
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(28),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Center(child: Image.asset('assets/bilder/logo.png', width: 64, height: 64)),
                    const SizedBox(height: 8),
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      for (var i = 0; i < 4; i++)
                        Container(
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          width: i == (schritt == 2 ? 1 : schritt) ? 22 : 8,
                          height: 8,
                          decoration: BoxDecoration(color: i <= schritt ? _hell : Colors.white24, borderRadius: BorderRadius.circular(4)),
                        ),
                    ]),
                    const SizedBox(height: 28),
                    inhalt,
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Sperrbildschirm

class SperrScreen extends StatefulWidget {
  /// [nachStart]: nach dem Entsperren zur Liste; sonst einfach schließen.
  /// Mit [grund] dient der Bildschirm nur zur Bestätigung einer Aktion
  /// (z. B. Klient entfernen): abbrechbar, liefert `true` bei Erfolg.
  const SperrScreen({super.key, this.nachStart = true, this.grund});
  final bool nachStart;
  final String? grund;
  @override
  State<SperrScreen> createState() => _SperrScreenState();
}

class _SperrScreenState extends State<SperrScreen> {
  int get pinLaenge => Sicherheit.pinLaenge;
  String pin = '';
  bool fehler = false;
  bool prueft = false;
  Duration warten = Duration.zero;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _wartenPruefen();
    if (Sicherheit.biometrie && widget.grund == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _finger());
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _wartenPruefen() async {
    final w = await Sicherheit.wartezeit();
    if (!mounted) return;
    setState(() => warten = w);
    _t?.cancel();
    if (w > Duration.zero) {
      _t = Timer.periodic(const Duration(seconds: 1), (_) async {
        final r = await Sicherheit.wartezeit();
        if (!mounted) return;
        setState(() => warten = r);
        if (r == Duration.zero) _t?.cancel();
      });
    }
  }

  void _offen() {
    if (widget.grund != null) {
      Navigator.of(context).pop(true);
    } else if (widget.nachStart) {
      zurApp(context);
    } else {
      Navigator.of(context).pop();
    }
  }

  Future<void> _finger() async {
    final ok = await Sicherheit.biometriePruefen(widget.grund ?? 'Arrivo entsperren');
    if (ok && mounted) _offen();
  }

  Future<void> _ziffer(String z) async {
    if (prueft || warten > Duration.zero || pin.length >= pinLaenge) return;
    setState(() {
      fehler = false;
      pin += z;
    });
    if (pin.length < pinLaenge) return;
    setState(() => prueft = true);
    final ok = await Sicherheit.pinPruefen(pin);
    if (!mounted) return;
    if (ok) {
      _offen();
      return;
    }
    HapticFeedback.heavyImpact();
    setState(() {
      fehler = true;
      prueft = false;
    });
    await _wartenPruefen();
    await Future.delayed(const Duration(milliseconds: 600));
    if (mounted) setState(() => pin = '');
  }

  Future<void> _vergessen() async {
    final ja = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('PIN vergessen?'),
        content: const Text(
            'Deine Daten liegen nur auf diesem Handy und sind mit der PIN geschützt. Ohne PIN kann Arrivo nur zurückgesetzt werden.\n\nDabei werden ALLE Klienten, Wege und Fotos gelöscht.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Abbrechen')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Alles löschen'),
          ),
        ],
      ),
    );
    if (ja != true) return;
    await store.allesLoeschen();
    await Sicherheit.allesLoeschen();
    touren.allesLoeschen();
    await arbeitszeit.allesLoeschen();
    await abgleich.entfernen();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const EinrichtungScreen()), (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final gesperrt = warten > Duration.zero;
    final bestaetigen = widget.grund != null;
    return PopScope(
      canPop: bestaetigen,
      child: Scaffold(
        body: DecoratedBox(
          decoration: _verlauf,
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Image.asset('assets/bilder/logo.png', width: 76, height: 76),
                  const SizedBox(height: 14),
                  Text(bestaetigen ? widget.grund! : (Sicherheit.name.isNotEmpty ? 'Hallo ${Sicherheit.name}' : 'Arrivo'),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white, fontSize: bestaetigen ? 24 : 28, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  Text(
                    gesperrt
                        ? 'Zu viele Versuche. Bitte ${warten.inSeconds + 1} s warten.'
                        : fehler
                            ? 'Falsche PIN'
                            : (Sicherheit.biometrie ? 'Finger auflegen oder PIN eingeben' : 'PIN eingeben'),
                    style: TextStyle(color: fehler || gesperrt ? const Color(0xFFFF9A8C) : Colors.white70, fontSize: 16),
                  ),
                  const SizedBox(height: 30),
                  Opacity(
                    opacity: gesperrt ? .4 : 1,
                    child: PinFeld(
                      laenge: pin.length,
                      max: pinLaenge,
                      fehler: fehler,
                      onZiffer: _ziffer,
                      onLoeschen: () => setState(() => pin = pin.substring(0, pin.length - 1)),
                      onFinger: Sicherheit.biometrie ? _finger : null,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextButton(
                    onPressed: bestaetigen ? () => Navigator.of(context).pop(false) : _vergessen,
                    style: TextButton.styleFrom(foregroundColor: Colors.white70),
                    child: Text(bestaetigen ? 'Abbrechen' : 'PIN vergessen?'),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Einstellungen

class EinstellungenScreen extends StatefulWidget {
  const EinstellungenScreen({super.key});
  @override
  State<EinstellungenScreen> createState() => _EinstellungenScreenState();
}

class _EinstellungenScreenState extends State<EinstellungenScreen> {
  bool? bioDa;

  @override
  void initState() {
    super.initState();
    Sicherheit.biometrieVerfuegbar().then((v) {
      if (mounted) setState(() => bioDa = v);
    });
  }

  Future<void> _name() async {
    final c = TextEditingController(text: Sicherheit.name);
    final n = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Dein Name'),
        content: TextField(controller: c, autofocus: true, textCapitalization: TextCapitalization.words),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Abbrechen')),
          TextButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Speichern')),
        ],
      ),
    );
    if (n != null && n.isNotEmpty) {
      await Sicherheit.nameSetzen(n);
      setState(() {});
    }
  }

  Future<void> _pinAendern() async {
    final ok = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => const _PinAendernScreen()));
    if (ok == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Neue PIN gespeichert.')));
    }
  }

  Future<void> _bio(bool an) async {
    if (an) {
      final ok = await Sicherheit.biometriePruefen('Fingerabdruck für Arrivo bestätigen');
      if (!ok) return;
    }
    await Sicherheit.biometrieSetzen(an);
    setState(() {});
  }

  Future<void> _zuruecksetzen() async {
    final ja = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Arrivo zurücksetzen?'),
        content: const Text('Alle Klienten, Wege, Fotos, dein Name und deine PIN werden gelöscht. Das lässt sich nicht rückgängig machen.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Abbrechen')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), style: TextButton.styleFrom(foregroundColor: Colors.red), child: const Text('Alles löschen')),
        ],
      ),
    );
    if (ja != true) return;
    await store.allesLoeschen();
    await Sicherheit.allesLoeschen();
    touren.allesLoeschen();
    await arbeitszeit.allesLoeschen();
    await abgleich.entfernen();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const EinrichtungScreen()), (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Einstellungen')),
      body: ListView(children: [
        ListTile(leading: const Icon(Icons.person), title: const Text('Name'), subtitle: Text(Sicherheit.name), onTap: _name),
        ListTile(leading: const Icon(Icons.pin), title: const Text('PIN ändern'), onTap: _pinAendern),
        SwitchListTile(
          secondary: const Icon(Icons.fingerprint),
          title: const Text('Mit Fingerabdruck entsperren'),
          subtitle: bioDa == false ? const Text('Auf diesem Handy ist kein Fingerabdruck eingerichtet.') : null,
          value: Sicherheit.biometrie,
          onChanged: bioDa == true ? _bio : null,
        ),
        const ListTile(
          leading: Icon(Icons.lock_clock),
          title: Text('Automatische Sperre'),
          subtitle: Text('Nach 5 Minuten im Hintergrund'),
        ),
        const Divider(),
        ListenableBuilder(
          listenable: abgleich,
          builder: (context, _) => ListTile(
            leading: Icon(abgleich.eingerichtet ? (abgleich.fehler ? Icons.cloud_off : Icons.cloud_done) : Icons.sync_lock),
            title: const Text('Abgleich mit NAS'),
            subtitle: Text(!abgleich.eingerichtet
                ? 'Klienten verschlüsselt zwischen Handys teilen'
                : abgleich.fehler
                    ? abgleich.meldung
                    : abgleich.zuletzt != null
                        ? 'Zuletzt um ${uhrzeit(abgleich.zuletzt!)}'
                        : 'Eingerichtet'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AbgleichScreen())),
          ),
        ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.delete_forever, color: Colors.red),
          title: const Text('Arrivo zurücksetzen', style: TextStyle(color: Colors.red)),
          subtitle: const Text('Löscht alle Daten auf diesem Handy'),
          onTap: _zuruecksetzen,
        ),
      ]),
    );
  }
}

class _PinAendernScreen extends StatefulWidget {
  const _PinAendernScreen();
  @override
  State<_PinAendernScreen> createState() => _PinAendernScreenState();
}

class _PinAendernScreenState extends State<_PinAendernScreen> {
  int schritt = 0; // 0 alte PIN, 1 neue, 2 wiederholen
  String alt = '', neu = '', neu2 = '';
  bool fehler = false;
  String meldung = 'Aktuelle PIN eingeben';

  String get aktuell => [alt, neu, neu2][schritt];
  int get laenge => schritt == 0 ? Sicherheit.pinLaenge : Sicherheit.neuePinLaenge;

  Future<void> _ziffer(String z) async {
    if (aktuell.length >= laenge) return;
    setState(() {
      fehler = false;
      if (schritt == 0) alt += z;
      if (schritt == 1) neu += z;
      if (schritt == 2) neu2 += z;
    });
    if (aktuell.length < laenge) return;
    if (schritt == 0) {
      if (await Sicherheit.pinPruefen(alt)) {
        setState(() {
          schritt = 1;
          meldung = 'Neue 4-stellige PIN';
        });
      } else {
        final w = await Sicherheit.wartezeit();
        setState(() {
          fehler = true;
          alt = '';
          meldung = w > Duration.zero ? 'Zu viele Versuche, bitte später nochmal.' : 'Falsche PIN';
        });
      }
    } else if (schritt == 1) {
      setState(() {
        schritt = 2;
        meldung = 'Neue PIN wiederholen';
      });
    } else {
      if (neu2 == neu) {
        await Sicherheit.pinSetzen(neu);
        if (mounted) Navigator.pop(context, true);
      } else {
        setState(() {
          fehler = true;
          neu = '';
          neu2 = '';
          schritt = 1;
          meldung = 'Stimmte nicht überein. Neue PIN nochmal eingeben.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(backgroundColor: Colors.transparent, foregroundColor: Colors.white, title: const Text('PIN ändern')),
      body: DecoratedBox(
        decoration: _verlauf,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(meldung, style: TextStyle(color: fehler ? const Color(0xFFFF9A8C) : Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
                const SizedBox(height: 30),
                PinFeld(
                  laenge: aktuell.length,
                  max: laenge,
                  fehler: fehler,
                  onZiffer: _ziffer,
                  onLoeschen: () => setState(() {
                    if (schritt == 0) alt = alt.substring(0, alt.length - 1);
                    if (schritt == 1) neu = neu.substring(0, neu.length - 1);
                    if (schritt == 2) neu2 = neu2.substring(0, neu2.length - 1);
                  }),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Fragt vor heiklen Aktionen nach Fingerabdruck oder PIN.
Future<bool> identitaetBestaetigen(BuildContext context, String grund) async {
  if (Sicherheit.biometrie && await Sicherheit.biometriePruefen(grund)) return true;
  if (!context.mounted) return false;
  final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => SperrScreen(grund: grund)));
  return ok == true;
}
