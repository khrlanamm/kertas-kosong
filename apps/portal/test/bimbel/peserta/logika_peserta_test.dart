import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/bimbel/model_kelas.dart';
import 'package:portal/data/bimbel/model_presensi.dart';
import 'package:portal/data/bimbel/model_program.dart';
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

  test('panduan di atas sampai kelas pertama sendiri selesai', () {
    final mulai = DateTime.utc(2027, 3, 2, 2);
    final selesai = DateTime.utc(2027, 3, 2, 3, 30);
    final daftar = [_p('A', 'pu', mulai), _p('A', 'ppu', DateTime.utc(2027, 3, 3, 2)), pertemuanUji('A', 'pbm', 1)];
    bool diAtas(List<Pertemuan>? semua, DateTime pada) => panduanDiAtas(semua, 'A', pada);
    expect(diAtas(daftar, mulai.subtract(const Duration(days: 1))), isTrue, reason: 'akan datang');
    expect(diAtas(daftar, mulai.add(const Duration(minutes: 5))), isTrue, reason: 'sedang berlangsung');
    expect(diAtas(daftar, selesai.subtract(const Duration(seconds: 1))), isTrue);
    expect(diAtas(daftar, selesai), isFalse, reason: 'baru selesai');
    expect(diAtas(const [], selesai), isTrue, reason: 'belum ada pertemuan');
    expect(diAtas([_p('B', 'pu', mulai)], selesai), isTrue, reason: 'kelas lain yang selesai');
    // Selama memuat letaknya tidak ditebak, supaya kartunya tidak berpindah begitu jadwalnya datang.
    expect(diAtas(null, mulai), isFalse, reason: 'memuat');
  });

  group('kelas yang bisa dikejar', () {
    const rekaman = 'https://youtu.be/rek';
    final senin = DateTime.utc(2027, 3, 1, 2);
    final sekarang = DateTime.utc(2027, 3, 8, 5);
    final batasSenin = DateTime.utc(2027, 3, 15, 3, 30);

    List<KelasKejar> kejar(
      List<Pertemuan> pertemuan, {
      List<Absen> absen = const [],
      List<Abstrak> abstrak = const [],
      ProgramBimbel? program,
      String? kelas = 'A',
      DateTime? pada,
    }) => kelasBisaDikejar(program: program ?? programContoh(), kelas: kelas, pertemuan: pertemuan, absen: absen, abstrak: abstrak, sekarang: pada ?? sekarang);

    List<String> id(List<KelasKejar> daftar) => [for (final k in daftar) '${k.pertemuan.id} ${k.sebab.name}'];

    test('terlewat: kelas sendiri yang selesai, ada rekamannya, belum diabsen, dan belum ada abstraknya', () {
      final p = _p('A', 'pu', senin, rekaman: rekaman);
      final k = kejar([p]).single;
      expect((k.pertemuan.id, k.sebab, k.batas), ('A_pu_1', SebabKejar.terlewat, batasSenin));
      expect(kejar([_p('A', 'pu', senin)]), isEmpty, reason: 'rekaman belum ada');
      expect(kejar([_p('B', 'pu', senin, rekaman: rekaman)]), isEmpty, reason: 'kelas lain');
      expect(kejar([p], kelas: null), isEmpty, reason: 'belum dibagi kelas');
      expect(kejar([p], absen: [absenUji('pu', 1, 'A')]), isEmpty, reason: 'sudah absen');
      for (final status in [StatusAbstrak.diajukan, StatusAbstrak.diterima]) {
        expect(kejar([p], abstrak: [_abstrak('A_pu_1', status)]), isEmpty, reason: status.name);
      }
      expect(kejar([p], pada: DateTime.utc(2027, 3, 1, 3)), isEmpty, reason: 'belum selesai');
      expect(id(kejar([p], pada: batasSenin)), ['A_pu_1 terlewat'], reason: 'tepat di batas');
      expect(kejar([p], pada: batasSenin.add(const Duration(minutes: 1))), isEmpty, reason: 'lewat batas');
    });

    test('selama absennya masih terbuka kelasnya belum masuk: absen masih bisa (A7-u01)', () {
      final tutup = DateTime.utc(2027, 3, 1, 4, 30);
      final p = _p('A', 'pu', senin, absenSampai: tutup, rekaman: rekaman);
      final sebelum = tutup.subtract(const Duration(minutes: 1));
      final ditolak = [_abstrak('A_pu_1', StatusAbstrak.ditolak)];
      expect(kejar([p], pada: sebelum), isEmpty);
      expect(kejar([p], abstrak: ditolak, pada: sebelum), isEmpty);
      expect(id(kejar([p], pada: tutup)), ['A_pu_1 terlewat']);
      expect(id(kejar([p], abstrak: ditolak, pada: tutup)), ['A_pu_1 ditolak']);
    });

    test('ditolak: hanya selama masih bisa dikirim ulang', () {
      final p = _p('A', 'pu', senin, rekaman: rekaman);
      final ditolak = [_abstrak('A_pu_1', StatusAbstrak.ditolak)];
      expect(id(kejar([p], abstrak: ditolak)), ['A_pu_1 ditolak']);
      expect(kejar([p], abstrak: ditolak, pada: batasSenin.add(const Duration(minutes: 1))), isEmpty);
      expect(kejar([p], abstrak: ditolak, absen: [absenUji('pu', 1, 'A')]), isEmpty, reason: 'sesudah itu tercatat hadir');
    });

    test('sudah hadir di kelas lain untuk mapel dan fase yang sama: tidak ditagih', () {
      final p = _p('A', 'pu', senin, rekaman: rekaman);
      expect(kejar([p], absen: [absenUji('pu', 1, 'B', lintas: true)]), isEmpty);
      expect(id(kejar([p], absen: [absenUji('pu', 2, 'B', lintas: true), absenUji('ppu', 1, 'B', lintas: true)])), ['A_pu_1 terlewat'], reason: 'fase atau mapel lain');
      expect(id(kejar([p], absen: [absenUji('pu', 1, 'B', lintas: true)], abstrak: [_abstrak('A_pu_1', StatusAbstrak.ditolak)])), ['A_pu_1 ditolak'], reason: 'abstrak yang sudah dikirim tetap diingatkan');
    });

    test('poin abstrak 0: kelas terlewat tidak ditagih, abstrak yang ditolak tetap', () {
      final kasus = Map<String, dynamic>.from(kasusSah('program').first.data);
      final tanpaPoin = ProgramBimbel.dariMap(idProgramContoh, {...kasus, 'poin': {...(kasus['poin'] as Map), 'abstrak': 0}});
      expect(tanpaPoin.poin.abstrak, 0);
      final pu = _p('A', 'pu', senin, rekaman: rekaman);
      final ppu = _p('A', 'ppu', senin, rekaman: rekaman);
      expect(id(kejar([pu, ppu], program: tanpaPoin, abstrak: [_abstrak('A_ppu_1', StatusAbstrak.ditolak)])), ['A_ppu_1 ditolak']);
    });

    test('program yang sudah berakhir atau ditandai selesai tidak punya apa-apa untuk dikejar', () {
      // Program contoh berakhir 26 April 2027; pertemuan 20 April masih dalam 14 hari.
      final p = _p('A', 'pu', DateTime.utc(2027, 4, 20, 2), rekaman: rekaman);
      expect(id(kejar([p], pada: DateTime.utc(2027, 4, 25, 2))), ['A_pu_1 terlewat']);
      expect(kejar([p], pada: DateTime.utc(2027, 4, 27, 2)), isEmpty);
      expect(kejar([p], program: programContoh(nama: 'tampilNama lengkap dan rekaman diturunkan'), pada: DateTime.utc(2027, 4, 25, 2)), isEmpty);
    });

    test('urutan: yang ditolak dulu, lalu batas terdekat', () {
      final daftar = [
        _p('A', 'pbm', DateTime.utc(2027, 3, 3, 2), rekaman: rekaman),
        _p('A', 'pk', DateTime.utc(2027, 3, 5, 2), rekaman: rekaman),
        _p('A', 'pu', senin, rekaman: rekaman),
        _p('A', 'ppu', DateTime.utc(2027, 3, 4, 2), rekaman: rekaman),
      ];
      expect(
        id(kejar(daftar, abstrak: [_abstrak('A_pk_1', StatusAbstrak.ditolak), _abstrak('A_ppu_1', StatusAbstrak.ditolak)])),
        ['A_ppu_1 ditolak', 'A_pk_1 ditolak', 'A_pu_1 terlewat', 'A_pbm_1 terlewat'],
      );
    });
  });
}
