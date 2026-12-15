import 'package:anfahrt/screens/karte.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Gitter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    c.drawRect(Offset.zero & s, Paint()..color = const Color(0xFFEFEADF));
    final p = Paint()
      ..color = const Color(0xFF8899AA)
      ..strokeWidth = 3;
    for (var x = 0.0; x < s.width; x += 60) {
      c.drawLine(Offset(x, 0), Offset(x, s.height), p);
    }
    for (var y = 0.0; y < s.height; y += 60) {
      c.drawLine(Offset(0, y), Offset(s.width, y), p);
    }
    final m = s.center(Offset.zero);
    c.drawLine(Offset(m.dx, 0), m, Paint()
      ..color = const Color(0xFF1F5FD6)
      ..strokeWidth = 14);
    c.drawCircle(m, 18, Paint()..color = const Color(0xFFE8601A));
  }

  @override
  bool shouldRepaint(_) => false;
}

void main() {
  testWidgets('Kippen', (t) async {
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 2.7;
    final w = Kippen(aktiv: true, child: CustomPaint(painter: _Gitter(), size: Size.infinite));
    await t.pumpWidget(Directionality(textDirection: TextDirection.ltr, child: w));
    await expectLater(find.byWidget(w), matchesGoldenFile('bilder/kippen.png'));
  }, tags: 'bild');
}
