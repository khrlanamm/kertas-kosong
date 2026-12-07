import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/wilayah.dart';

void main() {
  test('data wilayah lengkap: 38 provinsi, 514 kabupaten/kota, negara tanpa Indonesia', () {
    final w = Wilayah.urai(File('assets/wilayah.json').readAsStringSync(), File('assets/negara.json').readAsStringSync());
    expect(w.provinsi, hasLength(38));
    expect(w.provinsi.values.fold<int>(0, (n, k) => n + k.length), 514);
    expect(w.provinsi['Jawa Timur'], contains('Kabupaten Gresik'));
    expect(w.negara, contains('Malaysia'));
    expect(w.negara, isNot(contains('Indonesia')));
  });
}
