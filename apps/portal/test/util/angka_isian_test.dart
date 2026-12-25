import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/model.dart';
import 'package:portal/util/angka_isian.dart';

// Cara portal membaca isian angka harus sama dengan server (functions/src/penilaian.ts, `bacaAngka`): vektornya satu berkas.

Soal _isian(List<String> kunci, {bool numerik = true}) =>
    Soal(id: 's', subtesId: 'pk', urutan: 1, tipe: TipeSoal.isian, teks: 'Berapa?', kunciIsian: KunciIsian(jawaban: kunci, numerik: numerik));

void main() {
  test('angka dibaca sama dengan server', () {
    final vektor = jsonDecode(File('../../functions/test/fixtures/bimbel/vektor-isian.json').readAsStringSync()) as Map<String, dynamic>;
    for (final v in (vektor['angka'] as List).cast<Map<String, dynamic>>()) {
      expect(bacaAngkaIsian(v['teks'] as String), [for (final n in v['bacaan'] as List) (n as num).toDouble()], reason: jsonEncode(v));
    }
  });

  test('keterangan untuk peserta', () {
    for (final (teks, keterangan) in [
      ('', null),
      ('12', null),
      ('-3', null),
      ('3 1/2', 'Terbaca sebagai 3,5.'),
      ('3/4', 'Terbaca sebagai 0,75.'),
      ('10,0', 'Terbaca sebagai 10.'),
      ('dua', 'Belum terbaca sebagai angka. Tulis angkanya saja, misalnya 12, 2,5, 3/4, atau 3 1/2.'),
      ('1.250', 'Terbaca sebagai 1250 atau 1,25. Keduanya diperiksa saat dinilai.'),
      ('1.250.000', 'Terbaca sebagai 1250000.'),
      ('1.234.567,89', 'Terbaca sebagai 1234567,89.'),
      ('0,00001', 'Terbaca sebagai 0,00001.'),
      ('3,14159', 'Terbaca sebagai 3,14159.'),
      ('0,12345678', 'Terbaca sebagai 0,12345678.'),
      ('3/7', 'Terbaca sebagai sekitar 0,4286.'),
      ('1/700', 'Terbaca sebagai sekitar 0,001429.'),
      ('100000/7', 'Terbaca sebagai sekitar 14285,7143.'),
      ('1.250/3', 'Terbaca sebagai sekitar 416,6667 atau 0,4167. Keduanya diperiksa saat dinilai.'),
      ('1.100/2.500', 'Terbaca sebagai 0,44.'),
      ('0,333...', 'Terbaca sebagai 0,333.'),
    ]) {
      expect(keteranganAngka(teks), keterangan, reason: '"$teks"');
    }
  });

  test('angka ringkas: koma desimal, tanpa titik ribuan, tanpa nol di belakang', () {
    expect(tulisAngkaRingkas(1250), '1250');
    expect(tulisAngkaRingkas(0.1 + 0.2), '0,3');
    expect(tulisAngkaRingkas(0.0000001), '0,0000001');
    expect(tulisAngkaRingkas(-1250000.75), '-1250000,75');
    expect(tulisAngkaRingkas(1.5e30), '1.5e+30', reason: 'nol di pangkatnya tidak ikut dibuang');
  });

  group('kunci isian angka', () {
    test('kunci yang bukan angka ditolak, karena semua peserta akan dinilai salah', () {
      expect(_isian(['dua setengah']).periksa(), 'Kunci "dua setengah" bukan angka. Perbaiki, atau matikan "Jawaban berupa angka".');
      expect(_isian(['12', '12 50']).periksa(), contains('"12 50" bukan angka'));
      expect(_isian(['fotosintesis'], numerik: false).periksa(), isNull);
    });

    test('kunci yang punya dua arti ditolak dengan menyebut keduanya', () {
      expect(_isian(['1.250']).periksa(), 'Kunci "1.250" bisa berarti 1250 atau 1,25. Tulis ribuan tanpa titik, atau desimal dengan koma.');
      expect(_isian(['1.250'], numerik: false).periksa(), isNull);
    });

    test('kunci dengan tepat satu arti diterima', () {
      expect(_isian(['0.125', '1.250,5', '1.250.000', '3/4', '3 1/2', '1.100/2.500', '0,333...', '\u22123', '']).periksa(), isNull);
      expect(_isian(['12', '12']).periksa(), isNull, reason: 'baris kunci yang sama tidak merugikan siapa pun');
    });
  });
}
