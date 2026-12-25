import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/bimbel/model_kelas.dart';
import 'package:portal/data/bimbel/model_presensi.dart';
import 'package:portal/halaman/bimbel/peserta/logika_peserta.dart';

import '../bantu/fixture_bimbel.dart';
import 'bantu_peserta.dart';

// Aturan murni beranda peserta (A-199). Waktu dalam UTC; WIB = UTC + 7.

Abstrak _abstrak(String pertemuanId, StatusAbstrak status) =>
    Abstrak(id: Abstrak.buatId(pertemuanId, uidPesertaContoh), uid: uidPesertaContoh, pertemuanId: pertemuanId, teks: 'Ringkasan.', status: status);

/// Pertemuan 90 menit yang mulai [mulai]; absennya terbuka sampai [absenSampai] bila diisi.
Pertemuan _p(String kelas, String mapel, DateTime mulai, {int fase = 1, DateTime? absenSampai, String rekaman = ''}) => pertemuanUji(
  kelas,
  mapel,
  fase,
  mulai: mulai,
  selesai: mulai.add(const Duration(minutes: 90)),
  absenDibuka: absenSampai != null,
  absenSampai: absenSampai,
  linkRekaman: rekaman,
);

void main() {
  test('pertemuan yang poinnya sudah tercatat: yang diabsen dan yang abstraknya diterima', () {
    expect(pertemuanSudahTercatat(const [], const []), isEmpty);
    expect(
      pertemuanSudahTercatat(
        [absenUji('pu', 1, 'A'), absenUji('ppu', 1, 'B', lintas: true)],
        [_abstrak('A_pbm_1', StatusAbstrak.diterima), _abstrak('A_pk_1', StatusAbstrak.diajukan), _abstrak('A_lbi_1', StatusAbstrak.ditolak)],
      ),
      {'A_pu_1', 'B_ppu_1', 'A_pbm_1'},
    );
  });

  group('rencana kelas sendiri', () {
    // PU 09.00 sampai 10.30 WIB dengan absen terbuka sampai 11.30.
    final pu = _p('A', 'pu', DateTime.utc(2027, 3, 2, 2), absenSampai: DateTime.utc(2027, 3, 2, 4, 30));
    final ppuDekat = _p('A', 'ppu', DateTime.utc(2027, 3, 2, 3, 45));
    final ppuJauh = _p('A', 'ppu', DateTime.utc(2027, 3, 2, 4, 35));
    final selesaiPu = DateTime.utc(2027, 3, 2, 3, 35);

    /// Id kartu utama, disusul id daftar berikutnya.
    List<String?> rencana(List<Pertemuan> semua, DateTime sekarang, {Set<String> sudahAbsen = const {}}) {
      final r = rencanaKelasSendiri(semua, 'A', sekarang, sudahAbsen: sudahAbsen);
      return [r.utama?.id, for (final p in r.berikutnya) p.id];
    }

    test('kelas yang berlangsung selalu utama, juga bila sudah diabsen dan kelas berikutnya sebentar lagi', () {
      final ppu = _p('A', 'ppu', DateTime.utc(2027, 3, 2, 3, 40));
      for (final sudah in [<String>{}, {'A_pu_1'}]) {
        expect(rencana([pu, ppu], DateTime.utc(2027, 3, 2, 3, 29), sudahAbsen: sudah), ['A_pu_1', 'A_ppu_1']);
      }
    });

    test('kelas berikutnya yang Meet-nya sudah bisa dibuka mendahului kelas selesai yang absennya masih terbuka', () {
      expect(rencana([pu, ppuDekat], selesaiPu), ['A_ppu_1', 'A_pu_1']);
      // Tepat 15 menit sebelum mulai, dan semenit sebelumnya.
      expect(rencana([pu, ppuDekat], DateTime.utc(2027, 3, 2, 3, 30)), ['A_ppu_1', 'A_pu_1']);
      expect(rencana([pu, ppuJauh], DateTime.utc(2027, 3, 2, 4, 19)), ['A_pu_1', 'A_ppu_1']);
      expect(rencana([pu, ppuJauh], DateTime.utc(2027, 3, 2, 4, 20)), ['A_ppu_1', 'A_pu_1']);
    });

    test('kelas berikutnya masih lama: kelas selesai yang belum diabsen tetap utama', () {
      expect(rencana([pu, ppuJauh], selesaiPu), ['A_pu_1', 'A_ppu_1']);
    });

    test('kelas yang selesai dan sudah diabsen tidak menjadi utama dan tidak masuk daftar', () {
      expect(rencana([pu, ppuJauh], selesaiPu, sudahAbsen: {'A_pu_1'}), ['A_ppu_1']);
      final semuaSudah = rencanaKelasSendiri([pu], 'A', selesaiPu, sudahAbsen: {'A_pu_1'});
      expect(semuaSudah.utama, isNull);
      expect(semuaSudah.adaPertemuan, isTrue, reason: 'dibedakan dari belum ada jadwal');
    });

    test('kelas yang belum mulai tetap tampil walau sudah diabsen lebih awal', () {
      expect(rencana([ppuJauh], selesaiPu, sudahAbsen: {'A_ppu_1'}), ['A_ppu_1']);
    });
  });

  test('kelas lain yang selesai dan sudah diabsen tidak tampil; yang berlangsung tetap tampil', () {
    final sekarang = DateTime.utc(2027, 3, 2, 3, 35);
    final selesai = _p('B', 'pu', DateTime.utc(2027, 3, 2, 2), absenSampai: DateTime.utc(2027, 3, 2, 4, 30));
    final berlangsung = _p('B', 'ppu', DateTime.utc(2027, 3, 2, 3), absenSampai: DateTime.utc(2027, 3, 2, 5));
    List<String> lain({Set<String> sudahAbsen = const {}}) => [for (final p in kelasLainBerlangsung([selesai, berlangsung], 'A', sekarang, sudahAbsen: sudahAbsen)) p.id];
    expect(lain(), ['B_pu_1', 'B_ppu_1']);
    expect(lain(sudahAbsen: {'B_pu_1', 'B_ppu_1'}), ['B_ppu_1']);
  });

}
