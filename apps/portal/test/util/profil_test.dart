import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:portal/util/bimbel/tautan_wa.dart';
import 'package:portal/util/profil.dart';

// Vektor yang sama dengan `functions/test/profil.test.ts`.
const _berkas = '../../functions/test/fixtures/bimbel/vektor-validasi.json';

void main() {
  final v = jsonDecode(File(_berkas).readAsStringSync()) as Map<String, dynamic>;
  List<Map<String, dynamic>> daftar(String k) => (v[k] as List).cast<Map<String, dynamic>>();

  group('cermin profil.ts', () {
    test('normalNoHpProfil', () {
      for (final x in daftar('noHpProfil')) {
        expect(normalNoHpProfil(x['masukan']), x['hasil'], reason: jsonEncode(x['masukan']));
      }
    });

    test('instansi', () {
      for (final x in daftar('instansi')) {
        expect(instansi(x['profil']), x['hasil'], reason: '${x['nama']}');
      }
    });

    test('periksaProfil', () {
      for (final x in daftar('profil')) {
        expect(periksaProfil(x['profil'], DateTime.parse(x['sekarang'] as String)), x['hasil'], reason: '${x['nama']}');
      }
    });

    test('usiaPada memakai tanggal WIB', () {
      // 16.59 UTC masih 31 Januari di WIB, 17.00 UTC sudah 1 Februari.
      expect(usiaPada('2009-02-01', DateTime.utc(2027, 1, 31, 16, 59)), 17);
      expect(usiaPada('2009-02-01', DateTime.utc(2027, 1, 31, 17)), 18);
      expect(dibawahUmur('2009-02-01', DateTime.utc(2027, 1, 31, 17)), isFalse);
      expect(dibawahUmur('2009-02-02', DateTime.utc(2027, 1, 31, 17)), isTrue);
      expect(dibawahUmur('2009-02-30', DateTime.utc(2027, 1, 31)), isFalse, reason: 'tanggal tidak ada');
      expect(dibawahUmur('', DateTime.utc(2027, 1, 31)), isFalse);
    });
  });

  group('label dan pesan', () {
    test('teksJenjang memakai urutan tetap dan melewati nilai asing', () {
      expect(teksJenjang(['s2', 'sma', 'x']), 'Siswa SMA, Mahasiswa/Lulusan S2');
      expect(teksJenjang(const []), '');
    });

    test('pesan formulir sejalan dengan periksaProfil', () {
      final kini = DateTime.utc(2027, 1, 31);
      expect(cekAlamat('Jl. 1'), isNull);
      expect(cekAlamat('Jl. '), isNotNull);
      expect(cekKodePos('61161'), isNull);
      expect(cekKodePos('6116'), isNotNull);
      expect(cekTahun('1980', 'Tahun masuk', kini), isNull);
      expect(cekTahun('1979', 'Tahun masuk', kini), isNotNull);
      expect(cekTahun('2028', 'Tahun masuk', kini), isNotNull);
      expect(cekNoHpProfil('+65 9123 4567'), isNull);
      expect(cekNoHpProfil('12345'), isNotNull);
      expect(cekTanggalLahir('', kini), 'Tanggal lahir wajib diisi.');
      expect(cekTanggalLahir('2008-02-30', kini), 'Tanggal lahir tidak valid.');
    });
  });

  test('tautanWa: nomor luar negeri memakai kode negaranya sendiri', () {
    expect(tautanWa('+6591234567').toString(), 'https://wa.me/6591234567');
    expect(tautanWa('+62 812-3456-7890').toString(), 'https://wa.me/6281234567890');
    expect(tautanWa('081234567890').toString(), 'https://wa.me/6281234567890');
  });
}
