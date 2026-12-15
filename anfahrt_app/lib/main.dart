import 'package:material_ui/material_ui.dart';

import 'model.dart';
import 'screens/liste.dart';

late final Store store;

const blau = Color(0xFF1F5FD6); // Parkplatz
const orange = Color(0xFFE8601A); // Eingang

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  store = await Store.laden();
  runApp(const AnfahrtApp());
}

class AnfahrtApp extends StatelessWidget {
  const AnfahrtApp({super.key});

  ThemeData _theme(Brightness b) {
    final cs = ColorScheme.fromSeed(seedColor: blau, brightness: b, primary: b == Brightness.light ? blau : const Color(0xFF8FB0FF));
    return ThemeData(
      colorScheme: cs,
      useMaterial3: true,
      inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder(), isDense: false),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: const Size(48, 52), textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Anfahrtskarte',
      debugShowCheckedModeBanner: false,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      home: const ListeScreen(),
    );
  }
}
