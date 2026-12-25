import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:portal/widget/pilih_negara.dart';

void main() {
  final semua = (jsonDecode(File('assets/negara.json').readAsStringSync()) as List).cast<String>();
  List<String> cari(String q) => [for (final n in semua) if (cocokNegara(n, q)) n];

  test('nama lain hanya untuk negara yang ada di daftar, dan masing-masing menemukan negaranya', () {
    expect(semua, containsAll(namaLainNegara.keys));
    for (final MapEntry(key: negara, value: lain) in namaLainNegara.entries) {
      for (final x in lain) {
        expect(cari(x), contains(negara), reason: x);
        expect(cari(x.toUpperCase()), contains(negara), reason: x.toUpperCase());
      }
    }
  });

  test('ejaan yang lazim, spasi yang hilang, dan tanda petik biasa', () {
    expect(cari('cina'), ['Tiongkok']);
    expect(cari('Chin'), ['Tiongkok'], reason: 'baru diketik sebagian');
    expect(cari('hongkong'), ['Hong Kong DAK Tiongkok']);
    expect(cari('HONG KONG'), ['Hong Kong DAK Tiongkok']);
    expect(cari('selandiabaru'), ['Selandia Baru']);
    expect(cari("cote d'ivoire"), hasLength(1));
    for (final (ketikan, negara) in const [
      ('hongaria', 'Hungaria'),
      ('Turkey', 'Turki'),
      ('Canada', 'Kanada'),
      ('Italy', 'Italia'),
      ('Spain', 'Spanyol'),
      ('Brazil', 'Brasil'),
      ('Mexico', 'Meksiko'),
      ('Sweden', 'Swedia'),
      ('Norway', 'Norwegia'),
      ('Morocco', 'Maroko'),
      ('Yemen', 'Yaman'),
      ('Czech', 'Ceko'),
    ]) {
      expect(cari(ketikan), [negara], reason: ketikan);
    }
    expect(cari('Ireland'), contains('Irlandia'));
  });

  test('nama lain dicocokkan dari depannya saja, supaya hasilnya tidak bercampur', () {
    expect(cari('rab'), ['Arab Saudi', 'Uni Emirat Arab'], reason: 'dari nama bakunya');
    expect(cari('states'), isEmpty);
    expect(cari('uk'), containsAll(['Inggris Raya', 'Ukraina']));
  });

  test('kotak cari kosong menampilkan semuanya; yang tidak ada tidak menampilkan apa pun', () {
    expect(cari(''), semua);
    expect(cari('  '), semua);
    expect(cari('xyz'), isEmpty);
  });
}
