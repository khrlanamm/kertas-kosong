import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/bimbel/model_presensi.dart';
import 'package:portal/halaman/bimbel/admin/widget_program.dart' show galatKonflik, pesanKonflikSimpan;
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/layanan/bimbel/pesan_skema.dart';
import 'package:portal/layanan/fungsi.dart' show pesanGalat;

import 'bantu/fixture_bimbel.dart' show muatFixture;

/// Konstruktor `FirebaseFunctionsException` bertanda protected; subkelas tes boleh memakainya.
class _GalatFungsi extends FirebaseFunctionsException {
  _GalatFungsi(String code, String? message, {super.details}) : super(code: code, message: message ?? '');
}

void main() {
  group('peta kode ke pesan Indonesia', () {
    // Pesan server berbahasa Inggris atau kode huruf besar (bawaan Firebase) tidak boleh sampai ke pengguna.
    final harapan = <String, String>{
      'unauthenticated': 'Silakan masuk terlebih dahulu.',
      'permission-denied': 'Kamu tidak punya izin untuk melakukan ini.',
      'not-found': 'Data tidak ditemukan.',
      'failed-precondition': 'Tindakan ini belum bisa dilakukan saat ini.',
      'invalid-argument': 'Data yang dikirim tidak sesuai. Periksa lagi isiannya.',
      'aborted': 'Server sedang sibuk. Coba lagi.',
      'resource-exhausted': 'Terlalu banyak permintaan. Tunggu sebentar lalu coba lagi.',
      'already-exists': 'Data sudah ada.',
      'unavailable': 'Server tidak dapat dihubungi. Periksa koneksi lalu coba lagi.',
      'deadline-exceeded': 'Server tidak dapat dihubungi. Periksa koneksi lalu coba lagi.',
      'internal': 'Terjadi kesalahan di server. Coba lagi.',
    };

    for (final e in harapan.entries) {
      test('${e.key} dengan pesan server berbahasa Inggris', () {
        final g = GalatBimbel.dari(_GalatFungsi(e.key, 'Missing or insufficient permissions.'));
        expect(g.kode, e.key);
        expect(g.pesan, e.value);
        expect(g.alasan, isNull);
        expect(g.toString(), e.value);
      });

      test('${e.key} tanpa pesan server', () {
        expect(GalatBimbel.dari(_GalatFungsi(e.key, null)).pesan, e.value);
      });
    }

    test('kode lain memakai pesan umum', () {
      for (final kode in ['cancelled', 'unknown', 'out-of-range', 'unimplemented', 'data-loss', 'kode-baru']) {
        expect(GalatBimbel.dari(_GalatFungsi(kode, 'INTERNAL')).pesan, GalatBimbel.pesanUmum, reason: kode);
      }
    });

    test('peta mencakup semua kode yang disebut kontrak', () {
      expect(GalatBimbel.pesanPerKode.keys, containsAll(harapan.keys));
    });
  });

  // SDK JavaScript Firebase 13 menempelkan status HTTP ke pesan callable. Yang diterima portal di peramban bukan pesan server
  // apa adanya, jadi akhirannya dibuang sebelum ditampilkan atau dibandingkan.
  group('akhiran status HTTP dari SDK web', () {
    test('dibuang dari pesan yang ditampilkan', () {
      for (final (kode, status) in [('failed-precondition', 400), ('permission-denied', 403), ('aborted', 409)]) {
        expect(GalatBimbel.dari(_GalatFungsi(kode, 'Kuota pendaftaran sudah penuh. [$status]')).pesan, 'Kuota pendaftaran sudah penuh.');
        expect(pesanGalat(_GalatFungsi(kode, 'Kuota pendaftaran sudah penuh. [$status]')), 'Kuota pendaftaran sudah penuh.');
      }
    });

    test('pesan konflik simpan tetap dikenali', () {
      expect(galatKonflik(_GalatFungsi('aborted', '$pesanKonflikSimpan [409]')), isTrue);
    });

    test('kode huruf besar berakhiran status tidak lolos ke pengguna', () {
      expect(GalatBimbel.dari(_GalatFungsi('internal', 'INTERNAL [500]')).pesan, 'Terjadi kesalahan di server. Coba lagi.');
    });

    test('permintaan yang tidak sampai ke server dibaca sebagai koneksi terputus', () {
      final putus = GalatBimbel.dari(_GalatFungsi('internal', 'internal [0]'));
      expect(putus.pesan, GalatBimbel.pesanTakTerjangkau);
      expect(putus.kode, 'unavailable', reason: 'absen QR mengulang sendiri hanya untuk kode jaringan');
      expect(pesanGalat(_GalatFungsi('unavailable', 'unavailable [503]')), GalatBimbel.pesanTakTerjangkau);
      expect(pesanGalat(_GalatFungsi('resource-exhausted', 'resource-exhausted [429]')), 'Terlalu banyak permintaan. Tunggu sebentar lalu coba lagi.');
      expect(pesanGalat(_GalatFungsi('internal', 'internal')), 'Terjadi kesalahan di server. Coba lagi.');
    });

    test('angka dalam kurung siku di tengah pesan dibiarkan', () {
      expect(GalatBimbel.dari(_GalatFungsi('aborted', 'Soal [123] sudah dipakai.')).pesan, 'Soal [123] sudah dipakai.');
    });
  });

  group('pesan server dipakai bila Indonesia dan pendek', () {
    test('pesan kontrak dipakai apa adanya', () {
      for (final pesan in [
        'Kuota pendaftaran sudah penuh.',
        'Kamu masih terdaftar di program lain: Bimbel UTBK.',
        'Persetujuan orang tua atau wali wajib untuk peserta di bawah 18 tahun.',
        'Data sudah diubah orang lain. Muat ulang.',
        'Tanggal berakhir harus minimal 26 April 2027.',
        'Terlalu banyak percobaan. Coba lagi dalam 3 menit.',
        'Kuota penuh; naikkan kuota dulu.',
        'Hanya admin atau pemilik yang boleh melihat foto.',
        'Program sedang dihapus.',
      ]) {
        final g = GalatBimbel.dari(_GalatFungsi('failed-precondition', pesan));
        expect(g.pesan, pesan);
        expect(g.kode, 'failed-precondition');
      }
    });

    test('spasi tepi dibuang', () {
      expect(GalatBimbel.dari(_GalatFungsi('not-found', '  Program tidak ditemukan.  ')).pesan, 'Program tidak ditemukan.');
    });

    test('pesan bawaan Firebase dan Inggris ditolak', () {
      for (final pesan in ['INTERNAL', 'UNAUTHENTICATED', 'DEADLINE_EXCEEDED', 'Request failed', 'The caller does not have permission', 'Missing or insufficient permissions.']) {
        expect(GalatBimbel.pesanIndonesiaPendek(pesan), isFalse, reason: pesan);
      }
    });

    test('pesan panjang, kosong, atau banyak baris ditolak', () {
      expect(GalatBimbel.pesanIndonesiaPendek('Terlalu panjang ${'x' * 200}.'), isFalse);
      expect(GalatBimbel.pesanIndonesiaPendek(''), isFalse);
      expect(GalatBimbel.pesanIndonesiaPendek('   '), isFalse);
      expect(GalatBimbel.pesanIndonesiaPendek(null), isFalse);
      expect(GalatBimbel.pesanIndonesiaPendek('Baris satu.\nBaris dua.'), isFalse);
      expect(GalatBimbel.pesanIndonesiaPendek('Pas ${'x' * 190}.'), isTrue);
    });

    test('pesan panjang dari server jatuh ke peta kode', () {
      final g = GalatBimbel.dari(_GalatFungsi('aborted', 'Pesan ${'panjang ' * 40}'));
      expect(g.pesan, 'Server sedang sibuk. Coba lagi.');
    });
  });

  // Server menolak masukan dengan teks untuk log, misalnya "masukan.perubahan.deskripsi: panjang harus 0..5000". Vektornya sama dengan
  // tes server (functions/test/unit/pesan-skema.test.mjs), yang menjaga teks mentahnya tetap seperti ini.
  group('pesan pemeriksa bentuk server diterjemahkan (A-210)', () {
    const muatUlang = 'Data yang dikirim tidak dikenali server. Muat ulang halaman, lalu coba lagi.';
    const tidakSesuai = 'Data yang dikirim tidak sesuai. Periksa lagi isiannya.';
    String tampil(String pesan) => GalatBimbel.dari(_GalatFungsi('invalid-argument', pesan)).pesan;
    final vektor = muatFixture('vektor-pesan-skema');

    test('pola pengenalnya sama dengan yang dijaga tes server', () {
      expect(polaPesanSkema.pattern, vektor['pola']);
    });

    for (final k in (vektor['kasus'] as List).cast<Map<String, dynamic>>()) {
      test('${k['nama']}', () {
        expect(tampil(k['pesan'] as String), k['hasil']);
        expect(tampil('${k['pesan']} [400]'), k['hasil'], reason: 'dengan akhiran status HTTP dari SDK web');
      });
    }

    test('teks tanpa jalur kolom', () {
      expect(tampil('Masukan tidak valid.'), tidakSesuai);
      for (final pesan in ['Aksi tidak dikenal.', 'Tindakan tidak dikenal.', 'Parameter ujianId tidak valid.']) {
        expect(tampil(pesan), muatUlang, reason: pesan);
      }
    });

    test('rentang poin memakai nama isiannya, bukan kunci datanya', () {
      expect(tampil('Poin kodeDetik harus bilangan bulat 20 sampai 300.'), 'Pergantian kode QR (detik) harus 20 sampai 300.');
      expect(tampil('Poin hadir harus bilangan bulat 0 sampai 100.'), 'Poin hadir harus 0 sampai 100.');
      expect(tampil('Poin aneh harus bilangan bulat 0 sampai 100.'), tidakSesuai);
    });

    test('kolom tanpa label, aturan silang, dan jalur yang sangat panjang tidak menampilkan jalurnya', () {
      expect(tampil('kuota: harus 1..300 untuk bimbel'), 'Kuota peserta harus 1 sampai 300.');
      expect(tampil('struktur: kelas x mapel x fase maksimal 100 pertemuan'), tidakSesuai);
      expect(tampil('absenSampai: wajib saat absen dibuka'), tidakSesuai);
      expect(tampil('masukan.isian.${'q' * 200}.teks: panjang harus 0..2000'), 'Salah satu jawabanmu paling banyak 2000 karakter (satu emoji bisa dihitung dua atau lebih).');
    });

    test('setiap label dengan setiap aturan menjadi kalimat tanpa jalur, tanda kurung siku, atau tempat isian yang tersisa', () {
      const aturan = [
        'wajib',
        'harus teks',
        'harus larik',
        'harus objek',
        'harus true atau false',
        'harus bilangan bulat',
        'harus bilangan bulat tak nol, maksimal 1000',
        'harus 0..50',
        'harus 100..1500 karakter',
        'panjang harus 0..5000',
        'panjang harus 1..60',
        'panjang harus 3..200',
        'jumlah harus 0..4',
        'nilai tidak dikenal',
        'bentuk tidak sah',
        'tanggal WIB tidak sah',
        'tautan tidak sah',
        'harus tautan https',
        'nomor harus 1..60 karakter: huruf, angka, spasi, atau . / _ ( ) -',
      ];
      for (final kunci in labelKolomSkema.keys) {
        final jalur = kunci.replaceFirst('isian.*', 'isian.q1').replaceFirst('*', 'fasilitator').replaceAll('[]', '[2]');
        for (final a in aturan) {
          final hasil = tampil('masukan.perubahan.$jalur: $a');
          final keterangan = '$jalur: $a = $hasil';
          expect(hasil, isNot(anyOf(tidakSesuai, muatUlang)), reason: keterangan);
          expect(hasil, isNot(matches(RegExp(r'masukan|perubahan\.|\.\.|[\[\]{}*]'))), reason: keterangan);
          expect(hasil, matches(RegExp(r'^[A-Z].*\.$')), reason: keterangan);
        }
      }
    });
  });

  group('alasan absen', () {
    test('semua alasan di kontrak terbaca dari details.alasan', () {
      for (final a in AlasanAbsen.values) {
        final g = GalatBimbel.dari(_GalatFungsi('failed-precondition', 'Hanya peserta program ini yang bisa absen.', details: {'alasan': a.nilai}));
        expect(g.alasan, a);
      }
    });

    test('alasan tidak dikenal atau details bukan peta menjadi null', () {
      expect(GalatBimbel.dari(_GalatFungsi('failed-precondition', 'Gagal.', details: {'alasan': 'aneh'})).alasan, isNull);
      expect(GalatBimbel.dari(_GalatFungsi('failed-precondition', 'Gagal.', details: 42)).alasan, isNull);
      expect(GalatBimbel.dari(_GalatFungsi('failed-precondition', 'Gagal.')).alasan, isNull);
    });

    test('details peta disimpan utuh di rincian (alasan sertifikat dan id formulir survei)', () {
      final g = GalatBimbel.dari(
        _GalatFungsi('failed-precondition', 'Isi survei dulu untuk membuka sertifikat.', details: {'alasan': 'survei', 'kabar': ['survei-1']}),
      );
      expect(g.alasan, isNull, reason: 'bukan alasan absen');
      expect(g.alasanTeks, 'survei');
      expect(g.rincian['kabar'], ['survei-1']);
      expect(GalatBimbel.dari(_GalatFungsi('failed-precondition', 'Gagal.', details: 42)).rincian, isEmpty);
      expect(GalatBimbel.dari(_GalatFungsi('failed-precondition', 'Gagal.', details: {'alasan': 7})).alasanTeks, isNull);
    });

    test('abstrak sudah diterima (A-108): alasan dikenali dan pesan server Indonesia dipakai apa adanya', () {
      const pesan = 'Abstrakmu untuk pertemuan ini sudah diterima, jadi kamu tidak perlu absen.';
      final g = GalatBimbel.dari(_GalatFungsi('failed-precondition', pesan, details: {'alasan': 'abstrakDiterima'}));
      expect(g.alasan, AlasanAbsen.abstrakDiterima);
      expect(g.pesan, pesan);
      expect(g.terkunciSementara, isFalse);
      // Pesan hadir manual (fasilitator) lolos penyaring pesan Indonesia pendek, jadi tampil apa adanya.
      const manual = 'Abstrak peserta ini sudah diterima untuk pertemuan ini. Tolak abstraknya dulu bila peserta ternyata hadir.';
      expect(GalatBimbel.dari(_GalatFungsi('failed-precondition', manual)).pesan, manual);
    });

    test('terlalu banyak percobaan: alasan dan pesan menetap', () {
      final g = GalatBimbel.dari(
        _GalatFungsi('resource-exhausted', 'Terlalu banyak percobaan. Minta fasilitator membuka ulang absen.', details: {'alasan': 'terlaluBanyak'}),
      );
      expect(g.alasan, AlasanAbsen.terlaluBanyak);
      expect(g.pesan, 'Terlalu banyak percobaan. Minta fasilitator membuka ulang absen.');
      expect(g.terkunciSementara, isFalse);
    });

    test('kunci sementara membawa sisaDetik', () {
      final g = GalatBimbel.dari(
        _GalatFungsi('resource-exhausted', 'Terlalu banyak percobaan. Coba lagi dalam 5 menit.', details: {'alasan': 'terkunci', 'sisaDetik': 287}),
      );
      expect(g.sisaDetik, 287);
      expect(g.terkunciSementara, isTrue);
      expect(g.pesan, 'Terlalu banyak percobaan. Coba lagi dalam 5 menit.');
    });
  });

  test('jawabanHilang: panggilannya mungkin sudah dikerjakan server', () {
    for (final (kode, hilang) in [
      ('unavailable', true),
      ('deadline-exceeded', true),
      // Server sudah menjawab: dibatalkan atau ditolak.
      ('aborted', false),
      ('internal', false),
      ('failed-precondition', false),
    ]) {
      expect(GalatBimbel.dari(_GalatFungsi(kode, null)).jawabanHilang, hilang, reason: kode);
    }
    expect(GalatBimbel.dari(_GalatFungsi('internal', 'internal [0]')).jawabanHilang, isTrue, reason: 'koneksi putus di SDK web');
    expect(GalatBimbel.dari(TimeoutException('lama')).jawabanHilang, isTrue);
  });

  group('jenis galat lain', () {
    test('TimeoutException dibaca sebagai server tidak terjangkau', () {
      final g = GalatBimbel.dari(TimeoutException('lama'));
      expect(g.kode, 'deadline-exceeded');
      expect(g.pesan, 'Server tidak dapat dihubungi. Periksa koneksi lalu coba lagi.');
    });

    test('FirebaseException (mis. Firestore) memakai peta kode, bukan pesan Inggrisnya', () {
      final g = GalatBimbel.dari(FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied', message: 'Missing or insufficient permissions.'));
      expect(g.kode, 'permission-denied');
      expect(g.pesan, 'Kamu tidak punya izin untuk melakukan ini.');
      expect(GalatBimbel.dari(FirebaseException(plugin: 'cloud_firestore', code: 'unavailable')).pesan, GalatBimbel.pesanTakTerjangkau);
      expect(GalatBimbel.dari(FirebaseException(plugin: 'cloud_firestore', code: 'aneh')).pesan, GalatBimbel.pesanUmum);
    });

    test('GalatBimbel dikembalikan apa adanya', () {
      const asli = GalatBimbel(kode: 'x', pesan: 'Pesan.');
      expect(identical(GalatBimbel.dari(asli), asli), isTrue);
    });

    test('galat tak dikenal tidak membocorkan detail teknis', () {
      for (final e in [StateError('rahasia internal'), Exception('detail'), 'teks', 42]) {
        final g = GalatBimbel.dari(e);
        expect(g.kode, 'unknown');
        expect(g.pesan, GalatBimbel.pesanUmum);
        expect(g.pesan, isNot(contains('rahasia')));
      }
    });
  });
}
