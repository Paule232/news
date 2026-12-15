import 'package:material_ui/material_ui.dart';

import 'abgleich/abgleich.dart';

import 'model.dart';
import 'screens/sperre.dart';
import 'sicherheit.dart';
import 'screens/start.dart';
import 'tour.dart';
import 'zeit.dart';

late Store store;
late TourStore touren;
late Abgleich abgleich;
late ZeitStore arbeitszeit;
final navKey = GlobalKey<NavigatorState>();

const blau = Color(0xFF1F5FD6); // Parkplatz
const orange = Color(0xFFE8601A); // Eingang
const nachtblau = Color(0xFF0B2C79); // Arrivo-Grundfarbe

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  store = await Store.laden();
  touren = await TourStore.laden();
  arbeitszeit = await ZeitStore.laden();
  abgleich = Abgleich(store);
  await abgleich.laden();
  store.beiAenderung = abgleich.bald;
  abgleich.bald(sofort: true);
  await Sicherheit.laden();
  arbeitszeit.zaehlen(); // läuft noch ein Dienst, weiter Kilometer zählen
  runApp(const AnfahrtApp());
}

class AnfahrtApp extends StatefulWidget {
  const AnfahrtApp({super.key});
  @override
  State<AnfahrtApp> createState() => _AnfahrtAppState();
}

/// Sperrt die App wieder, wenn sie länger im Hintergrund war.
class _AnfahrtAppState extends State<AnfahrtApp> with WidgetsBindingObserver {
  DateTime? _weg;
  bool _gesperrt = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused || s == AppLifecycleState.hidden) {
      _weg ??= DateTime.now();
    } else if (s == AppLifecycleState.resumed) {
      abgleich.bald(sofort: true);
      final w = _weg;
      _weg = null;
      if (w != null && !_gesperrt && Sicherheit.eingerichtet && Sicherheit.navigationen == 0 && DateTime.now().difference(w) > Sicherheit.sperrNach) {
        _gesperrt = true;
        navKey.currentState
            ?.push(PageRouteBuilder(pageBuilder: (_, _, _) => const SperrScreen(nachStart: false), transitionDuration: Duration.zero))
            .then((_) => _gesperrt = false);
      }
    }
  }

  ThemeData _theme(Brightness b) {
    final cs = ColorScheme.fromSeed(seedColor: blau, brightness: b, primary: b == Brightness.light ? blau : const Color(0xFF8FB0FF));
    return ThemeData(
      colorScheme: cs,
      useMaterial3: true,
      fontFamily: 'Outfit',
      inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder(), isDense: false),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: const Size(48, 52), textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navKey,
      title: 'Arrivo',
      debugShowCheckedModeBanner: false,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      locale: const Locale('de'),
      supportedLocales: const [Locale('de')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: const StartScreen(),
    );
  }
}
