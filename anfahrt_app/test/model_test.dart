import 'package:anfahrt/model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Alte Einträge: Anrede wird vom Namen getrennt', () {
    final a = Klient.fromJson({'id': '1', 'kz': 'M-14', 'name': 'Frau M.'});
    expect((a.anrede, a.name, a.titel), ('Frau', 'M.', 'Frau M.'));
    final b = Klient.fromJson({'id': '2', 'kz': 'Herr', 'name': 'Herr'});
    expect((b.anrede, b.name, b.titel), ('Herr', '', 'Herr'));
    final c = Klient.fromJson({'id': '3', 'kz': 'HM', 'anrede': 'Herr', 'name': 'Müller'});
    expect(c.titel, 'Herr Müller');
    expect(Klient.fromJson(c.toJson()).titel, 'Herr Müller');
  });
}
