import 'dart:io';

import 'package:anfahrt/screens/navi_karte.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  testWidgets('Kartensymbole werden gezeichnet', (t) async {
    final s = await t.runAsync(() => naviSymbole(const [NaviMarker(LatLng(51, 9), 'st2')]));
    expect(s!.keys, containsAll(['ich', 'park', 'tuer', 'ziel', 'st2']));
    final ziel = Platform.environment['ARRIVO_SYMBOLE'];
    if (ziel != null) {
      for (final e in s.entries) {
        File('$ziel/${e.key}.png').writeAsBytesSync(e.value);
      }
    }
  });
}
