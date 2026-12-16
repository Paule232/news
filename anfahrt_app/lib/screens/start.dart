import 'package:material_ui/material_ui.dart';

import '../sicherheit.dart';
import 'sperre.dart';

/// Kurzer Startbildschirm: Abendbild, Logo und Name, dann weiter zur Liste.
class StartScreen extends StatefulWidget {
  const StartScreen({super.key});
  @override
  State<StartScreen> createState() => _StartScreenState();
}

class _StartScreenState extends State<StartScreen> with SingleTickerProviderStateMixin {
  late final AnimationController a = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..forward();
  bool weiter = false;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 1900), _weiter);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    precacheImage(const AssetImage('assets/bilder/hintergrund.jpg'), context);
    precacheImage(const AssetImage('assets/bilder/arrivo_logo.png'), context);
  }

  void _weiter() {
    if (weiter || !mounted) return;
    weiter = true;
    Navigator.of(context).pushReplacement(PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 500),
      pageBuilder: (_, _, _) => Sicherheit.eingerichtet ? const SperrScreen() : const EinrichtungScreen(),
      transitionsBuilder: (_, anim, _, kind) => FadeTransition(opacity: anim, child: kind),
    ));
  }

  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rein = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
    return Scaffold(
      backgroundColor: const Color(0xFF011675),
      body: GestureDetector(
        onTap: _weiter,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF011675), Color(0xFF17239F), Color(0xFF091987)],
            ),
          ),
          child: SafeArea(
            child: Column(children: [
              const Spacer(flex: 3),
              FadeTransition(
                opacity: rein,
                child: ScaleTransition(
                  scale: Tween(begin: .92, end: 1.0).animate(rein),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Image.asset('assets/bilder/arrivo_logo.png', fit: BoxFit.contain),
                  ),
                ),
              ),
              FadeTransition(
                opacity: rein,
                child: const Text('Bis vor die Tür.', style: TextStyle(color: Color(0xFFFFD6A8), fontSize: 20, fontWeight: FontWeight.w600)),
              ),
              const Spacer(flex: 4),
            ]),
          ),
        ),
      ),
    );
  }
}
