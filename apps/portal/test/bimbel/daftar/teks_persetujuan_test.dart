import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/bimbel/teks_persetujuan.dart';

// Persetujuan hanya sah bila orang tahu siapa yang bisa melihat datanya. Aturan akses mengizinkan SEMUA akun portal yang
// sudah masuk membaca slot (nama tim pengajar) dan rekaman, bukan hanya peserta program. Istilah pemirsa di teks harus sama
// dengan inventaris data (functions/src/bimbel/skema.ts) dan kebijakan privasi (apps/web/src/pages/privasi.astro).

const String _pemirsa = 'semua akun yang masuk ke portal ini';

void main() {
  group('tim pengajar', () {
    test('nama lengkap tampil di daftar tim pengajar dan terlihat semua akun yang masuk, bukan hanya peserta program', () {
      const t = TeksPersetujuan.stafTampilTim;
      expect(t, contains('Nama lengkapku tampil di daftar tim pengajar'));
      expect(t, contains(_pemirsa));
      expect(t, contains('bukan hanya peserta program'));
      expect(t, isNot(contains('semua peserta program')));
    });

    test('tetap tidak wajib: boleh dikosongkan dan pendaftaran tetap diproses', () {
      expect(TeksPersetujuan.stafTampilTimJudul, contains('tidak wajib'));
      expect(TeksPersetujuan.stafTampilTim, contains('Boleh dikosongkan'));
      expect(TeksPersetujuan.stafTampilTim, contains('pendaftaranmu tetap diproses'));
      // Tanpa izin namanya tidak hilang: yang tampil bentuk singkatnya (A-219).
      expect(TeksPersetujuan.stafTampilTim, contains('yang tampil hanya nama depan dan inisialmu'));
    });
  });

  group('pemirsa di semua persetujuan', () {
    test('rekaman dan tim pengajar memakai istilah pemirsa yang sama', () {
      for (final t in [TeksPersetujuan.pesertaRekaman, TeksPersetujuan.stafRekaman, TeksPersetujuan.izinOrangTua, TeksPersetujuan.stafTampilTim]) {
        expect(t, contains(_pemirsa));
      }
    });

    test('tidak ada persetujuan yang menyempitkan pemirsa menjadi peserta program saja', () {
      final semua = [
        TeksPersetujuan.pesertaData,
        TeksPersetujuan.pesertaRekaman,
        TeksPersetujuan.pesertaKontrak,
        TeksPersetujuan.izinOrangTua,
        TeksPersetujuan.seminarData,
        TeksPersetujuan.stafData,
        TeksPersetujuan.stafRekaman,
        TeksPersetujuan.stafTampilTim,
        TeksPersetujuan.stafKesanggupan,
      ];
      for (final t in semua) {
        expect(t.toLowerCase(), isNot(contains('semua peserta')), reason: t);
      }
    });
  });

  group('data yang disalin dari profil', () {
    test('peserta, staf, dan seminar menyebut data profil dan jawaban atau berkas, hanya panitia', () {
      for (final t in [TeksPersetujuan.pesertaData, TeksPersetujuan.stafData, TeksPersetujuan.seminarData]) {
        expect(t, contains('Data profilku'));
        expect(t, contains('foto profil'));
        expect(t, contains('berkas yang kukirim'));
        expect(t, contains('hanya panitia'));
        expect(t, contains('dihapus otomatis 2 tahun setelah program berakhir'));
      }
    });

    // Pendaftaran seminar tidak menyimpan salinan foto: yang dibuka panitia Foto Profil akun, dan itu baru hilang bersama akunnya.
    test('seminar: yang terhapus bersama pendaftaran hanya datanya, fotonya tetap di akun', () {
      const t = TeksPersetujuan.seminarData;
      expect(t, contains('Data pendaftaran ini ikut terhapus bila aku membatalkan pendaftaran atau menghapus akun'));
      expect(t, contains('Foto profilku tetap tersimpan di akunku sampai akunku dihapus.'));
      expect(t, isNot(contains('Data ini ikut terhapus')));
    });
  });
}
