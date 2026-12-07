import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:portal/data/bimbel/model_presensi.dart';
import 'package:portal/data/model.dart' show StatusPendaftar;
import 'package:portal/halaman/bimbel/admin/seminar/hitungan_hadir_seminar.dart';

import '../../bantu/bantu_csv.dart';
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
      final tidak = saringHadirSeminar(pendaftarSeminarContoh(), saringan: SaringanHadir.belum, cari: 'zzz');
      expect(tidak.utama, isEmpty);
      expect(tidak.menunggu, isEmpty);
    });
  });

  group('CSV', () {
    test('semua pendaftar urut nama: kehadiran di depan, disusul data pendaftaran seperti CSV pendaftar', () {
      final csv = csvHadirSeminar(pendaftarSeminarContoh(), program: seminarContoh());
      final kepala = uraiCsv(csv).first;
      expect(kepala.take(7), ['Nama', 'Email', 'Sekolah atau kampus', 'Status pendaftaran', 'Hadir', 'Waktu hadir', 'Cara hadir']);
      expect(kepala, containsAll(['Nomor WhatsApp', 'Tanggal lahir', 'Alamat', 'Status pendidikan', 'Versi kebijakan']));
      final baris = petaCsv(csv);
      expect([for (final b in baris) b['Nama']], ['Ani Lestari', 'Budi Santoso', 'Citra Dewi', 'Dodi Pratama', 'Eka Putri']);
      expect(baris[0]['Hadir'], 'Ya');
      expect(baris[0]['Waktu hadir'], contains('08.10'));
      expect(baris[0]['Cara hadir'], 'QR');
      expect(baris[1]['Cara hadir'], 'Dicatat admin');
      expect(baris[2]['Hadir'], 'Tidak');
      expect(baris[2]['Waktu hadir'], '');
      expect(baris[4]['Status pendaftaran'], 'Menunggu verifikasi');
    });

    test('nama berkas aman', () {
      expect(namaBerkasHadirSeminar('Seminar Contoh 2027!'), 'hadir-seminar-contoh-2027.csv');
      expect(namaBerkasHadirSeminar('  '), 'hadir-seminar.csv');
    });
  });
}
