import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_presensi.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/model.dart' show Pengguna;
import 'package:portal/halaman/bimbel/bersama/halaman_riwayat_poin.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';

import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import 'bantu_bersama.dart';

// Tes halaman Riwayat poin (`/peringkat/riwayat`): ringkasan per sumber dan per mapel, catatan dengan kelas dan mapel,
// saringan jenis, halaman bertahap, kosong, galat dengan Coba lagi, bukan peserta, dan tata letak.

const String _uid = uidPesertaContoh;

Hadiah _hadiah(String id, int poin, {String judul = 'Juara Tryout Akbar 1', String catatan = 'Peringkat 1', DateTime? waktu}) =>
    Hadiah(id: '${id}_$_uid', uid: _uid, kampanyeId: id, judul: judul, catatan: catatan, poin: poin, waktu: waktu ?? DateTime.utc(2027, 3, 5, 3));

Future<Lingkungan> _pasang(
  WidgetTester tester, {
  Keanggotaan? anggota,
  List<Absen>? absen,
  List<Abstrak> abstrak = const [],
  List<Hadiah>? hadiah,
  List<Koreksi>? koreksi,
  void Function(RepoPengintai r)? tambahan,
  double lebar = 390,
  double tinggi = 2400,
  double skala = 1.0,
}) => pasangHalaman(
  tester,
  const HalamanRiwayatPoin(),
  anggota: anggota ?? anggotaUji(PeranProgram.peserta),
  pertemuan: pertemuanLengkap(),
  lebar: lebar,
  tinggi: tinggi,
  skala: skala,
  siapkan: (r) {
    r.isiAbsenSaya(idProgramContoh, _uid, absen ?? [absenUji('A_pu_1', _uid, bonus: 2), absenUji('B_pk_1', _uid, lintas: true, waktu: DateTime.utc(2027, 3, 3, 3, 10))]);
    r.isiAbstrakSaya(idProgramContoh, _uid, abstrak);
    r.isiHadiahSaya(idProgramContoh, _uid, hadiah ?? [_hadiah('kam-1', 25)]);
    r.isiKoreksiSaya(idProgramContoh, _uid, koreksi ?? [Koreksi(id: 'k1', uid: _uid, delta: -3, alasan: 'Salah catat', waktu: DateTime.utc(2027, 3, 4))]);
    tambahan?.call(r);
  },
);

Finder _di(String judulKartu, Finder f) => find.descendant(of: find.ancestor(of: find.text(judulKartu), matching: find.byType(Card)).first, matching: f);

void main() {
  setUpAll(siapkanLokal);

  testWidgets('ringkasan per sumber, per mapel, dan catatan dengan mapel, kelas, pertemuan, hadiah, dan koreksi', (tester) async {
    await _pasang(
      tester,
      abstrak: [Abstrak(id: 'A_pu_1_$_uid', uid: _uid, pertemuanId: 'A_pu_1', status: StatusAbstrak.diterima, poin: 5, ditinjauPada: DateTime.utc(2027, 3, 2, 9))],
    );
    // 2 kali hadir: 20 dasar, bonus 2, abstrak 5, hadiah 25, koreksi -3 = 49.
    expect(_di('Ringkasan', find.text('2 kali hadir, 1 lintas kelas')), findsOneWidget);
    expect(_di('Ringkasan', find.text('+20')), findsOneWidget);
    expect(_di('Ringkasan', find.text('49')), findsOneWidget);
    expect(_di('Ringkasan', find.text('-3')), findsOneWidget);
    // Per mapel: PU 12 hadir + 5 abstrak, PK 10 (lintas kelas).
    expect(_di('Per mapel', find.text('Penalaran Umum')), findsOneWidget);
    expect(_di('Per mapel', find.text('1 kali hadir: 12 poin, abstrak 5 poin')), findsOneWidget);
    expect(_di('Per mapel', find.text('1 kali hadir (1 lintas kelas): 10 poin')), findsOneWidget);
    // Catatan: hadiah dengan judul kampanye dan catatan; kehadiran dengan judul pertemuan dan kelasnya.
    final catatan = _di('Semua catatan poin', find.byType(Column));
    expect(find.descendant(of: catatan.first, matching: find.text('Juara Tryout Akbar 1')), findsOneWidget);
    expect(find.descendant(of: catatan.first, matching: find.text('Peringkat 1')), findsOneWidget);
    expect(find.descendant(of: catatan.first, matching: find.text('Abstrak Penalaran Umum')), findsOneWidget);
    expect(find.descendant(of: catatan.first, matching: find.text('Sesi PK B fase 1')), findsOneWidget);
    expect(find.descendant(of: catatan.first, matching: find.text('Fase 1 · Kelas B')), findsOneWidget);
    expect(find.descendant(of: catatan.first, matching: find.text('10 dasar + 2 bonus')), findsOneWidget);
    expect(find.descendant(of: catatan.first, matching: find.text('Salah catat')), findsOneWidget);
  });

  testWidgets('jumlah catatan di bawah nol tampil 0 seperti di beranda, dengan keterangannya; 0 dan 10 tanpa keterangan (A-216)', (tester) async {
    Future<void> koreksi(int delta) => _pasang(
      tester,
      absen: [absenUji('A_pu_1', _uid)],
      hadiah: const [],
      koreksi: [Koreksi(id: 'k1', uid: _uid, delta: delta, alasan: 'Salah catat', waktu: DateTime.utc(2027, 3, 4))],
    );
    Finder total(String angka) => find.descendant(of: find.ancestor(of: find.text('Total'), matching: find.byType(Row)).first, matching: find.text(angka));
    await koreksi(-25);
    expect(total('0'), findsOneWidget);
    expect(_di('Ringkasan', find.text('Jumlah catatan -15. Poin tampil 0 sampai jumlahnya di atas 0.')), findsOneWidget);
    for (final (delta, angka) in [(-10, '0'), (0, '10')]) {
      await koreksi(delta);
      expect(total(angka), findsOneWidget, reason: '$delta');
      expect(find.textContaining('Jumlah catatan'), findsNothing, reason: '$delta');
    }
  });

  testWidgets('peserta tidak melihat siapa panitia yang memberi hadiah atau koreksi (A-216)', (tester) async {
    await _pasang(
      tester,
      hadiah: [Hadiah(id: 'kam-1_$_uid', uid: _uid, kampanyeId: 'kam-1', judul: 'Juara', poin: 5, olehUid: 'u-rina', waktu: DateTime.utc(2027, 3, 5))],
      koreksi: [Koreksi(id: 'k1', uid: _uid, delta: -3, alasan: 'Salah catat', olehUid: 'u-rina', waktu: DateTime.utc(2027, 3, 4))],
      tambahan: (r) => r.isiProfilTerbaru('u-rina', Pengguna.dariMap('u-rina', const {'nama': 'Rina Panitia'})),
    );
    expect(find.text('Salah catat'), findsOneWidget);
    expect(find.textContaining('Oleh'), findsNothing);
    expect(find.textContaining('Rina'), findsNothing);
  });

  testWidgets('saringan jenis dan Tampilkan lebih banyak', (tester) async {
    await _pasang(tester, hadiah: [for (var i = 0; i < 35; i++) _hadiah('kam-$i', 1, judul: 'Hadiah $i', catatan: '', waktu: DateTime.utc(2027, 3, 5, 0, i))]);
    expect(find.text('Hadiah (35)'), findsOneWidget);
    await tester.ensureVisible(find.text('Koreksi (1)'));
    await tester.tap(find.text('Koreksi (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Salah catat'), findsOneWidget);
    expect(find.text('Hadiah 34'), findsNothing);
    await tester.tap(find.text('Abstrak (0)'));
    await tester.pumpAndSettle();
    expect(find.text('Belum ada catatan abstrak.'), findsOneWidget);
    await tester.tap(find.text('Semua (38)'));
    await tester.pumpAndSettle();
    expect(find.text('Tampilkan lebih banyak (8 lagi)'), findsOneWidget);
    await tester.ensureVisible(find.text('Tampilkan lebih banyak (8 lagi)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tampilkan lebih banyak (8 lagi)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Tampilkan lebih banyak'), findsNothing);
    expect(find.text('Hadiah 0'), findsOneWidget);
  });

  testWidgets('kosong, galat dengan Coba lagi, dan bukan peserta', (tester) async {
    await _pasang(tester, absen: const [], hadiah: const [], koreksi: const []);
    expect(find.text('Belum ada poin'), findsOneWidget);

    final ling = await _pasang(tester, tambahan: (r) => r.gagal(KunciRepo.hadiahSaya(idProgramContoh, _uid), const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau)));
    expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
    ling.repo.isiHadiahSaya(idProgramContoh, _uid, [_hadiah('kam-1', 25)]);
    await tester.tap(find.text('Coba lagi'));
    await tester.pumpAndSettle();
    expect(find.text('Juara Tryout Akbar 1'), findsOneWidget);

    await _pasang(tester, anggota: anggotaUji(PeranProgram.tentor));
    expect(find.text('Riwayat poin hanya untuk peserta'), findsOneWidget);
  });

  for (final (lebar, tinggi) in ukuranLayar) {
    for (final skala in skalaTeks) {
      testWidgets('tanpa overflow pada $lebar x $tinggi, skala teks $skala', (tester) async {
        await _pasang(
          tester,
          abstrak: [Abstrak(id: 'A_pu_1_$_uid', uid: _uid, pertemuanId: 'A_pu_1', status: StatusAbstrak.diterima, poin: 5, catatan: 'Ringkasan rapi dan lengkap sekali')],
          hadiah: [_hadiah('kam-1', 1000, judul: 'Juara Tryout Akbar Nasional Gelombang Pertama Tahun 2027', catatan: 'Peringkat 1 Tryout Akbar Nasional Gelombang Pertama')],
          lebar: lebar,
          tinggi: tinggi,
          skala: skala,
        );
        expect(tester.takeException(), isNull);
      });
    }
  }
}
