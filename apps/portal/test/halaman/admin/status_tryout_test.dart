import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/model.dart';
import 'package:portal/halaman/admin/status_tryout.dart';

// Akibat mengubah subtes tryout yang sudah terbit, seperti dijelaskan ke admin sebelum disimpan. Yang sudah selesai menurut
// daftar subtes terkini ada di sesi_test.dart.

Ujian _tryout({bool terbit = true, int buka = 5, int tutup = 7, MetodeSkor metode = MetodeSkor.irt, bool urutanBebas = false}) => Ujian(
  id: 'u1',
  judul: 'Tryout Contoh',
  terbit: terbit,
  buka: DateTime.utc(2027, buka),
  tutup: DateTime.utc(2027, tutup),
  subtes: const [Subtes(id: 'pu', nama: 'Penalaran Umum', durasiDetik: 1200)],
  pengaturan: PengaturanUjian(metodeSkor: metode, urutanBebas: urutanBebas),
);

void main() {
  final sekarang = DateTime.utc(2027, 6);

  group('akibatUbahSubtes (A-224)', () {
    test('draf dan yang belum dibuka: tidak ada yang perlu ditanyakan', () {
      for (final u in [_tryout(terbit: false), _tryout(terbit: false, buka: 1, tutup: 2), _tryout(buka: 7, tutup: 8)]) {
        expect(akibatUbahSubtes(u, sekarang, tambah: true), isNull);
        expect(akibatUbahSubtes(u, sekarang, pindah: true), isNull);
        expect(akibatUbahSubtes(u, sekarang, durasi: true), isNull);
      }
    });

    test('sedang dibuka', () {
      for (final (metode, akhir) in const [
        (MetodeSkor.bobot, 'dihitung 200 untuk subtes itu, sehingga skor rata-ratanya turun.'),
        (
          MetodeSkor.irt,
          'dihitung 200 untuk subtes itu, sehingga skor rata-ratanya turun. Bila yang mengerjakannya kurang dari 50 orang, skor rata-rata '
              'tidak tersedia untuk semua peserta.',
        ),
      ]) {
        final u = _tryout(metode: metode);
        expect(akibatUbahSubtes(u, sekarang, tambah: true), endsWith(akhir), reason: metode.name);
        expect(akibatUbahSubtes(u, sekarang, pindah: true), startsWith('Urutan baru langsung berlaku.'));
        expect(akibatUbahSubtes(u, sekarang, durasi: true), 'Durasi baru hanya berlaku bagi peserta yang belum memulai subtes ini.');
        expect(akibatUbahSubtes(u, sekarang), isNull, reason: 'mengganti nama, singkatan, atau target tidak berakibat apa-apa');
      }
      expect(akibatUbahSubtes(_tryout(urutanBebas: true), sekarang, pindah: true), isNull, reason: 'pesertanya memilih urutan sendiri');
    });

    test('sudah ditutup: hanya menambah yang berakibat, dan akibatnya menurut metode skor', () {
      expect(
        akibatUbahSubtes(_tryout(buka: 1, tutup: 2, metode: MetodeSkor.bobot), sekarang, tambah: true),
        endsWith('Subtes itu dihitung 200 untuk semua peserta saat skor dihitung lagi.'),
      );
      expect(
        akibatUbahSubtes(_tryout(buka: 1, tutup: 2), sekarang, tambah: true),
        endsWith('Skor rata-rata tidak tersedia untuk semua peserta bila skor dihitung lagi.'),
      );
      expect(akibatUbahSubtes(_tryout(buka: 1, tutup: 2), sekarang, pindah: true, durasi: true), isNull);
    });
  });
}
