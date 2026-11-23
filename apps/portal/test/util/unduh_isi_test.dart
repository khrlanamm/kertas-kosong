import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:portal/util/unduh_isi.dart';

void main() {
  test('CSV diawali BOM UTF-8 supaya Excel membaca UTF-8', () {
    final b = byteUnduhan('a,b', 'text/csv');
    expect(b.take(3), [0xEF, 0xBB, 0xBF]);
    expect(utf8.decode(b.skip(3).toList()), 'a,b');
  });

  test('CSV dengan parameter charset tetap diberi BOM', () {
    expect(byteUnduhan('a', 'text/csv;charset=utf-8').first, 0xEF);
  });

  test('JSON tidak diawali BOM dan dapat diurai langsung', () {
    final b = byteUnduhan('{"nama":"Siti"}', 'application/json');
    expect(b.first, isNot(0xEF));
    expect(jsonDecode(utf8.decode(b)), {'nama': 'Siti'});
  });

  test('teks biasa tidak diawali BOM', () {
    expect(byteUnduhan('halo', 'text/plain').first, 'h'.codeUnitAt(0));
  });
}
