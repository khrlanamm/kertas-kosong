import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_program.dart' show PeranProgram;
import 'package:portal/data/bimbel/providers_bimbel.dart' show KonteksSaya;
import 'package:portal/data/model.dart';
import 'package:portal/halaman/siswa/daftar_tryout.dart';

import '../bimbel/bantu/fixture_bimbel.dart' show muatFontPortal;
import 'bantu_tryout_siswa.dart';

// Halaman detail dan daftar tryout menurut keadaan peserta (A-224): urutan daftarnya, dan siapa yang boleh mengerjakannya.

/// Jam server di halaman yang dipasang [pasangTryout].
final _sekarang = JamUji().server;

const _pu = Subtes(id: 'pu', nama: 'Penalaran Umum', singkatan: 'PU', durasiDetik: 1800);
const _pk = Subtes(id: 'pk', nama: 'Pengetahuan Kuantitatif', singkatan: 'PK', durasiDetik: 1200);

/// Tryout yang dibuka sebulan lalu dan ditutup [tutup] dari sekarang (negatif = sudah ditutup).
Ujian _tryout({
  String id = 'u1',
  String judul = 'Tryout Contoh',
  Duration buka = const Duration(days: -30),
  Duration tutup = const Duration(days: 1),
  List<Subtes> subtes = const [_pu, _pk],
  PengaturanUjian pengaturan = const PengaturanUjian(pengawasan: false),
  String? programId,
}) => Ujian(
  id: id,
  judul: judul,
  terbit: true,
  buka: _sekarang.add(buka),
  tutup: _sekarang.add(tutup),
  subtes: subtes,
  jumlahSoal: {for (final s in subtes) s.id: 20},
  pengaturan: pengaturan,
  programId: programId,
);

Sesi _sesi({List<String> selesai = const [], Map<String, HasilSubtes> hasil = const {}}) => Sesi(
  id: 'u1_x',
  uid: 'x',
  ujianId: 'u1',
  selesai: selesai.length == 2,
  subtesSelesai: selesai,
  hasil: hasil,
);

KonteksSaya _anggota(PeranProgram peran, {String programId = 'p1', StatusPendaftar status = StatusPendaftar.diterima}) => KonteksSaya(
  keanggotaan: Keanggotaan(uid: 'x', programId: programId, peran: peran, status: status),
);

final _tombolMulai = find.widgetWithText(FilledButton, 'Mulai');

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await muatFontPortal();
  });

  /// Halaman detail [ujian] dengan [sesi] peserta.
  Future<void> detail(WidgetTester tester, Ujian ujian, {Sesi? sesi, KonteksSaya? konteks}) async {
    await tester.pumpWidget(const SizedBox());
    await pasangTryout(
      tester,
      lokasi: alamatDetail,
      ujian: Stream.value(ujian),
      sesi: Stream.value([?sesi]),
      uid: 'x',
      konteks: konteks,
    );
  }

  bool menyala(WidgetTester tester, Finder f) => tester.widget<FilledButton>(f).onPressed != null;

  group('urutan dan label di daftar', () {
    test('yang sedang dibuka dulu, lalu yang akan dibuka, lalu yang sudah ditutup', () {
      Ujian u(String judul, int buka, int tutup) => _tryout(id: judul, judul: judul, buka: Duration(days: buka), tutup: Duration(days: tutup));
      final daftar = [
        u('Pekan depan', 7, 8),
        u('Lusa', 2, 3),
        u('Tutup sepekan lagi', -1, 7),
        u('Tutup besok', -2, 1),
        u('Kembar B', -2, 1),
        u('Sudah lama', -30, -20),
        u('Kemarin', -3, -1),
      ];
      expect(
        [for (final x in urutanTryoutSiswa(daftar, _sekarang)) x.judul],
        ['Kembar B', 'Tutup besok', 'Tutup sepekan lagi', 'Lusa', 'Pekan depan', 'Kemarin', 'Sudah lama'],
      );
      expect(daftar.first.judul, 'Pekan depan', reason: 'daftar aslinya tidak diubah');
    });

    Future<void> daftar(WidgetTester tester, List<Ujian> isi, {KonteksSaya? konteks, List<Sesi> sesi = const []}) async {
      await tester.pumpWidget(const SizedBox());
      await pasangTryout(tester, lokasi: '/ujian', daftar: Stream.value(isi), sesi: Stream.value(sesi), konteks: konteks);
    }

    testWidgets('tentor membaca tryout programnya "Sedang berlangsung"; tryout umum tetap bisa dikerjakan siapa saja', (tester) async {
      for (final (peran, programId, label) in const [
        (PeranProgram.tentor, 'p1', 'Sedang berlangsung'),
        (PeranProgram.fasilitator, 'p1', 'Sedang berlangsung'),
        (PeranProgram.tentor, null, 'Bisa dikerjakan sekarang'),
        (PeranProgram.peserta, 'p1', 'Bisa dikerjakan sekarang'),
      ]) {
        await daftar(tester, [_tryout(programId: programId)], konteks: _anggota(peran));
        expect(find.text(label), findsOneWidget, reason: '${peran.name}, $programId');
      }
    });

    testWidgets('tryout program lama tetap ada bagi yang pernah mengerjakannya, tidak bagi yang lain', (tester) async {
      final lama = _tryout(tutup: const Duration(days: -5), programId: 'p-lama');
      for (final konteks in [null, _anggota(PeranProgram.peserta, status: StatusPendaftar.menunggu), _anggota(PeranProgram.peserta)]) {
        await daftar(tester, [lama], konteks: konteks, sesi: [_sesi(selesai: const ['pu', 'pk'])]);
        expect(find.text('Selesai dikerjakan'), findsOneWidget);
        await daftar(tester, [lama], konteks: konteks);
        expect(find.text('Tryout Contoh'), findsNothing);
      }
    });
  });

  group('akun yang bukan peserta program tryout ini', () {
    final kalimat = find.textContaining(RegExp('Tryout ini (dikerjakan peserta|khusus peserta|hanya bisa dikerjakan)'));

    testWidgets('sebabnya disebut menurut akunnya, dan tidak ada tombol Mulai', (tester) async {
      for (final (konteks, teks) in [
        (_anggota(PeranProgram.tentor), 'Tryout ini dikerjakan peserta. Di sini kamu hanya bisa melihat jadwal dan subtesnya.'),
        (_anggota(PeranProgram.peserta, programId: 'p2'), 'Tryout ini khusus peserta program lain, jadi tidak bisa dikerjakan dengan akunmu.'),
        (_anggota(PeranProgram.peserta, status: StatusPendaftar.menunggu), 'Tryout ini hanya bisa dikerjakan peserta bimbel yang sudah diterima.'),
        (null, 'Tryout ini hanya bisa dikerjakan peserta bimbel yang sudah diterima.'),
      ]) {
        await detail(tester, _tryout(programId: 'p1'), konteks: konteks);
        expect(find.text(teks), findsOneWidget);
        expect(kalimat, findsOneWidget);
        expect(_tombolMulai, findsNothing);
        expect(find.byIcon(Icons.lock_outline), findsNothing);
      }
      await detail(tester, _tryout(programId: 'p1'), konteks: _anggota(PeranProgram.peserta));
      expect(kalimat, findsNothing);
      expect(menyala(tester, _tombolMulai), isTrue);
    });

    testWidgets('tryout program lama yang sudah ia kerjakan: hasil dan pembahasannya ada, tanpa kalimat larangan', (tester) async {
      const segera = PengaturanUjian(pengawasan: false, hasilSegera: true, tampilkanPembahasan: true);
      const hasil = {'pu': HasilSubtes(benar: 12, jumlah: 20)};
      final lama = _tryout(tutup: const Duration(days: -5), programId: 'p-lama', pengaturan: segera);
      await detail(tester, lama, sesi: _sesi(selesai: const ['pu'], hasil: hasil), konteks: _anggota(PeranProgram.peserta));
      expect(find.text('12/20 benar'), findsOneWidget);
      expect(find.text('Lihat pembahasan'), findsOneWidget);
      expect(kalimat, findsNothing);

      // Masih dibuka dan belum selesai: ia perlu tahu mengapa tidak bisa melanjutkan.
      final buka = _tryout(programId: 'p-lama', pengaturan: segera);
      await detail(tester, buka, sesi: _sesi(selesai: const ['pu'], hasil: hasil));
      expect(kalimat, findsOneWidget);
      expect(_tombolMulai, findsNothing);
      await detail(tester, buka, sesi: _sesi(selesai: const ['pu', 'pk']));
      expect(kalimat, findsNothing);
    });
  });
}
