import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:portal/data/bimbel/model_presensi.dart';
import 'package:portal/data/model.dart' show StatusPendaftar;
import 'package:portal/halaman/bimbel/admin/seminar/hitungan_hadir_seminar.dart';

import '../../bantu/bantu_seminar.dart';

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('hitungHadirSeminar', () {
    test('menghitung hadir hanya dari pendaftar diterima, dengan rincian cara dan jumlah menunggu', () {
      final daftar = [
        ...pendaftarSeminarContoh(),
        pendaftarSeminar(uid: 'u-fani', nama: 'Fani', hadir: (waktu: DateTime.utc(2027, 3, 6, 1, 30), cara: CaraHadir.kode)),
        // Ditolak tidak dihitung, walau (secara tak sah) punya catatan hadir.
        pendaftarSeminar(uid: 'u-gita', nama: 'Gita', status: StatusPendaftar.ditolak, hadir: (waktu: DateTime.utc(2027, 3, 6, 1, 40), cara: CaraHadir.qr)),
      ];
      final h = hitungHadirSeminar(daftar);
      expect(h, const HitunganHadirSeminar(diterima: 5, hadir: 3, qr: 1, kode: 1, manual: 1, menunggu: 1));
      expect(h.belum, 2);
      expect(h.lewat(CaraHadir.manual), 1);
      expect(teksHadirDari(h), '3 dari 5 peserta sudah hadir');
    });

    test('daftar kosong', () {
      final h = hitungHadirSeminar(const []);
      expect(h, const HitunganHadirSeminar());
      expect(teksHadirDari(h), '0 dari 0 peserta sudah hadir');
    });
  });

  group('saringHadirSeminar', () {
    test('belum hadir: diterima belum hadir urut nama, lalu menunggu terpisah', () {
      final b = saringHadirSeminar(pendaftarSeminarContoh().reversed, saringan: SaringanHadir.belum);
      expect([for (final d in b.utama) d.nama], ['Citra Dewi', 'Dodi Pratama']);
      expect([for (final d in b.menunggu) d.nama], ['Eka Putri']);
    });

    test('sudah hadir: terbaru dulu, tanpa menunggu', () {
      final s = saringHadirSeminar(pendaftarSeminarContoh(), saringan: SaringanHadir.sudah);
      expect([for (final d in s.utama) d.nama], ['Budi Santoso', 'Ani Lestari']);
      expect(s.menunggu, isEmpty);
    });

    test('pencarian nama, sekolah, dan email tanpa membedakan huruf besar', () {
      expect(saringHadirSeminar(pendaftarSeminarContoh(), saringan: SaringanHadir.belum, cari: 'citra').utama.single.uid, 'u-citra');
      expect(saringHadirSeminar(pendaftarSeminarContoh(), saringan: SaringanHadir.belum, cari: 'smk').menunggu.single.uid, 'u-eka');
      expect(saringHadirSeminar(pendaftarSeminarContoh(), saringan: SaringanHadir.sudah, cari: 'u-ani@').utama.single.uid, 'u-ani');
      expect(
        saringHadirSeminar(pendaftarSeminarContoh(), saringan: SaringanHadir.belum, cari: 'negeri  citra').utama.single.uid,
        'u-citra',
        reason: 'nama dan sekolah boleh digabung (A-212)',
      );
      final tidak = saringHadirSeminar(pendaftarSeminarContoh(), saringan: SaringanHadir.belum, cari: 'zzz');
      expect(tidak.utama, isEmpty);
      expect(tidak.menunggu, isEmpty);
    });
  });

  group('CSV', () {
    test('semua pendaftar urut nama dengan status, hadir, jam WIB, dan cara; tanpa kolom sensitif', () {
      final csv = csvHadirSeminar(pendaftarSeminarContoh());
      final baris = csv.replaceFirst('\uFEFF', '').trim().split(RegExp(r'\r?\n'));
      expect(baris.first, 'Nama;Email;Sekolah atau kampus;Status pendaftaran;Hadir;Waktu hadir;Cara hadir');
      expect(baris, hasLength(6));
      expect(baris[1], startsWith('Ani Lestari;u-ani@contoh.id;SMA Negeri 1;Diterima;Ya;'));
      expect(baris[1], contains('08.10'));
      expect(baris[1], endsWith(';QR'));
      expect(baris[2], endsWith(';Dicatat panitia'));
      expect(baris[3], 'Citra Dewi;u-citra@contoh.id;SMA Negeri 3;Diterima;Tidak;;');
      expect(baris[5], 'Eka Putri;u-eka@contoh.id;SMK Contoh;Menunggu verifikasi;Tidak;;');
      expect(csv, isNot(contains('081234567890')));
      expect(csv, isNot(contains('Jalan Contoh')));
    });

    test('nama berkas aman', () {
      expect(namaBerkasHadirSeminar('Seminar Contoh 2027!'), 'hadir-seminar-contoh-2027.csv');
      expect(namaBerkasHadirSeminar('  '), 'hadir-seminar.csv');
    });
  });
}
