import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/model.dart';
import 'package:portal/util/bimbel/tautan_wa.dart';
import 'package:portal/util/profil.dart';
import 'package:portal/widget/ringkasan_profil.dart';

import '../bimbel/daftar/bantu_daftar.dart' show penggunaLengkap;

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

    test('normalInstagramProfil', () {
      for (final x in daftar('instagramProfil')) {
        expect(normalInstagramProfil(x['masukan']), x['hasil'], reason: jsonEncode(x['masukan']));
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

  group('daftar data otomatis tidak melenceng dari periksaProfil', () {
    final kini = DateTime.utc(2027, 1, 31);
    final umum = {for (final k in kolomDataProfil) k.kunci};
    // Persetujuan bukan data yang ditampilkan.
    const bukanData = {'setujuData', 'setujuWali'};

    /// Semua kunci yang bisa diminta untuk [jenjang]: profil kosong, anak yang tinggal di luar negeri tanpa kota, dan
    /// kolom negara yang bentuknya salah.
    Set<String> diminta(String? jenjang) => {
      ...periksaProfil({'jenjang': jenjang}, kini),
      ...periksaProfil({'jenjang': jenjang, 'negara': 'Malaysia', 'tanggalLahir': '2015-01-01'}, kini),
      ...periksaProfil({'jenjang': jenjang, 'negara': 7}, kini),
    };

    test('setiap jenjang punya daftar kolom statusnya', () {
      expect(kolomDataStatus.keys, Kontrak.daftarJenjang);
    });

    for (final j in Kontrak.daftarJenjang) {
      test('$j: semua kunci yang diwajibkan ada di daftar, dan daftar status tidak memuat yang tidak diwajibkan', () {
        final status = {for (final k in kolomDataStatus[j]!) k.kunci};
        final kunci = diminta(j);
        expect(kunci, containsAll(['setujuData', 'setujuWali', 'kotaLuar', 'negara']), reason: 'pancingan tes masih bekerja');
        expect(kunci.difference(bukanData).difference({...umum, ...status, kolomJenjang.kunci}), isEmpty);
        expect(status.difference(kunci), isEmpty);
        expect(status.intersection(umum), isEmpty);
      });
    }

    test('jenjang kosong tercakup, dan pembagian kelompok mengikuti daftar', () {
      expect(diminta(null), contains(kolomJenjang.kunci));
      expect(kunciDataStatus(kolomJenjang.kunci), isTrue);
      for (final d in kolomDataStatus.values) {
        for (final k in d) {
          expect(kunciDataStatus(k.kunci), isTrue, reason: k.kunci);
        }
      }
      for (final k in umum) {
        expect(kunciDataStatus(k), isFalse, reason: k);
      }
    });

    test('setiap baris ringkasan profil masuk salah satu kelompok', () {
      for (final j in Kontrak.daftarJenjang) {
        for (final b in barisProfil({'jenjang': j, 'negara': 'Malaysia'})) {
          expect(umum.contains(b.kunci) || kunciDataStatus(b.kunci), isTrue, reason: '$j ${b.kunci}');
        }
      }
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

  group('nama lengkap', () {
    test('formulir meminta paling sedikit dua huruf', () {
      for (final n in ['A', '........', '12345', '\u{1F600}\u{1F600}\u{1F600}', 'A 1', '\u3164\u3164\u3164\u3164', '\u115F\u1160\uFFA0\u3164']) {
        expect(cekNamaProfil(n), 'Tulis nama lengkapmu dengan huruf, sesuai yang ingin tercetak di sertifikat.', reason: n);
      }
      for (final n in ['Al', 'Siti Aminah', "Nu'man", 'José', 'M. Al', '李明']) {
        expect(cekNamaProfil(n), isNull, reason: n);
      }
      expect(cekNamaProfil('  '), 'Nama lengkap wajib diisi.');
      expect(cekNamaProfil('x' * 101), 'Nama lengkap paling banyak 100 karakter.');
    });

    test('periksaProfil tidak memintanya: akun lama bernama satu huruf tetap lengkap', () {
      final lengkap = daftar('profil').firstWhere((x) => x['nama'] == 'sma lengkap');
      final kini = DateTime.parse(lengkap['sekarang'] as String);
      expect(periksaProfil({...lengkap['profil'] as Map<String, dynamic>, 'nama': 'A'}, kini), isEmpty);
    });

    test('inisial: huruf pertama utuh, atau tanda tanya bila kosong', () {
      expect(inisialNama(''), '?');
      expect(inisialNama('  '), '?');
      expect(inisialNama(' siti'), 'S');
      expect(inisialNama('\u{1F600}\u{1F600}'), '\u{1F600}');
    });
  });

  group('perubahanProfil (A-196)', () {
    Map<String, Object?> isi(String jenjang, [Map<String, Object?> ganti = const {}]) =>
        Pengguna.dariMap('u', {...penggunaLengkap(jenjang: jenjang).keSimpan(), ...ganti}).keSimpan();
    final sma = isi(Kontrak.jenjangSma);

    test('tidak ada yang berubah: kosong', () {
      for (final j in Kontrak.daftarJenjang) {
        expect(perubahanProfil(isi(j), isi(j)), isEmpty, reason: j);
      }
    });

    test('kolom yang berdiri sendiri: hanya kolom itu', () {
      expect(perubahanProfil(isi(Kontrak.jenjangSma, {'noHp': '081299990000'}), sma), {'noHp': '081299990000'});
    });

    test('kode pos: seluruh alamat ikut, tanpa nomor WhatsApp dan kolom lain', () {
      expect(perubahanProfil(isi(Kontrak.jenjangSma, {'kodePos': '61156'}), sma), {
        'negara': null,
        'kotaLuar': null,
        'provinsi': 'Jawa Timur',
        'kota': 'Kota Contoh',
        'alamat': 'Jalan Contoh Nomor 1',
        'kodePos': '61156',
      });
    });

    test('kembali tinggal di Indonesia: negara dan kota luar negeri dihapus', () {
      final luar = isi(Kontrak.jenjangSma, {'negara': 'Jepang', 'kotaLuar': 'Osaka'});
      final ubah = perubahanProfil(sma, luar);
      expect(ubah, containsPair('negara', null));
      expect(ubah, containsPair('kotaLuar', null));
    });

    test('pindah dari SMA ke S1: data sekolah dan minat dihapus', () {
      final s1 = isi(Kontrak.jenjangS1);
      expect(perubahanProfil(s1, sma), {
        'jenjang': Kontrak.jenjangS1,
        'sekolah': null,
        'kelas': null,
        'tahunLulus': null,
        'minat': null,
        's1': s1['s1'],
        's2': null,
      });
    });

    test('tanggal lahir atau versi kebijakan: persetujuannya ikut', () {
      for (final ganti in [
        {'tanggalLahir': '2006-02-03'},
        {'versiPersetujuan': '2025-01-01'},
      ]) {
        final ubah = perubahanProfil(isi(Kontrak.jenjangSma, ganti), sma);
        expect(ubah.keys, unorderedEquals(['tanggalLahir', 'setujuData', 'setujuWali', 'versiPersetujuan']), reason: '$ganti');
        expect(ubah, containsPair(ganti.keys.single, ganti.values.single));
      }
    });

    test('tanpa pembanding: semua kolom ditulis dan yang tidak berlaku dihapus', () {
      expect(perubahanProfil(sma, const {}), {...sma, 'negara': null, 'kotaLuar': null, 'tahunLulus': null, 's1': null, 's2': null});
    });
  });

  group('jenis kelamin (A-176)', () {
    test('wajib di formulir, hanya dua pilihan', () {
      expect(Kontrak.daftarJenisKelamin, ['lakiLaki', 'perempuan']);
      expect(labelJenisKelamin.keys, Kontrak.daftarJenisKelamin);
      expect(labelJenisKelamin.values, ['Laki-laki', 'Perempuan']);
      for (final j in Kontrak.daftarJenisKelamin) {
        expect(cekJenisKelamin(j), isNull, reason: j);
      }
      for (final j in [null, '', 'L', 'Laki-laki', 'lainnya']) {
        expect(cekJenisKelamin(j), 'Pilih jenis kelamin.', reason: '$j');
      }
    });

    test('periksaProfil tidak memintanya: akun lama tanpa jenis kelamin tetap lengkap', () {
      final lengkap = daftar('profil').firstWhere((x) => x['nama'] == 'sma lengkap');
      final kini = DateTime.parse(lengkap['sekarang'] as String);
      final profil = Map<String, dynamic>.of(lengkap['profil'] as Map<String, dynamic>);
      expect(profil.containsKey('jenisKelamin'), isFalse);
      expect(periksaProfil(profil, kini), isEmpty);
      expect(periksaProfil({...profil, 'jenisKelamin': 'perempuan'}, kini), isEmpty);
    });

    test('ringkasan profil: label, atau kosong bila belum diisi', () {
      String nilai(Map<String, Object?> p) => barisProfil(p).firstWhere((b) => b.kunci == 'jenisKelamin').nilai;
      expect(nilai({'jenisKelamin': 'lakiLaki'}), 'Laki-laki');
      expect(nilai({'jenisKelamin': 'perempuan'}), 'Perempuan');
      expect(nilai({}), '');
      expect(nilai({'jenisKelamin': 'asing'}), '');
    });
  });

  test('tautanWa: nomor luar negeri memakai kode negaranya sendiri', () {
    expect(tautanWa('+6591234567').toString(), 'https://wa.me/6591234567');
    expect(tautanWa('+62 812-3456-7890').toString(), 'https://wa.me/6281234567890');
    expect(tautanWa('081234567890').toString(), 'https://wa.me/6281234567890');
  });
}
