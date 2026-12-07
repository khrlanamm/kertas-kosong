import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_kelas.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/model.dart' show JenisProgram;
import 'package:portal/halaman/bimbel/admin/panel_kesiapan.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/tema.dart';

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';

const pid = idProgramContoh;

Map<String, Object?> butir(String kode, String pesan, String langkah) => {'kode': kode, 'pesan': pesan, 'langkah': langkah};

Map<String, Object?> hasilSiap() => {'tahap': Kontrak.tahapKesiapanMulaiKelas, 'blokir': <Object?>[], 'peringatan': <Object?>[]};

Map<String, Object?> hasilBlokir() => {
  'tahap': Kontrak.tahapKesiapanTerbit,
  'blokir': [
    butir('pertemuanBelumDibuat', 'Pertemuan belum dibuat. Buat dulu di langkah Struktur.', 'struktur'),
    butir('berakhirTidakSah', 'Tanggal berakhir belum diatur.', 'info'),
  ],
  'peringatan': [
    butir('jadwalFase1Kosong', 'Ada pertemuan Fase 1 yang belum berjadwal.', 'jadwal'),
    butir('slotTanpaTentor', 'Ada slot tanpa tentor atau fasilitator.', 'penempatan'),
  ],
};

Map<String, Object?> hasilPeringatan() => {
  'tahap': Kontrak.tahapKesiapanMulaiKelas,
  'blokir': <Object?>[],
  'peringatan': [butir('jadwalFase1Kosong', 'Ada pertemuan Fase 1 yang belum berjadwal.', 'jadwal')],
};

ProgramBimbel programContohPanel({JenisProgram jenis = JenisProgram.bimbel, List<String> jenjang = const ['sma']}) => ProgramBimbel(
  id: pid,
  jenis: jenis,
  judul: 'Program Uji',
  pertemuanDibuat: true,
  aturanPerPeran: {PeranProgram.peserta: AturanPeran(jenjang: jenjang)},
);

class Suasana {
  Suasana(this.repo, this.fungsi);

  final FakeRepoBimbel repo;
  final FakeFungsiBimbel fungsi;

  int get jumlahPanggilan => fungsi.panggilanUntuk(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramKesiapan).length;
}

Suasana siapkan(Map<String, Object?>? hasil, {JenisProgram jenis = JenisProgram.bimbel, List<String> jenjang = const ['sma']}) {
  final repo = FakeRepoBimbel();
  addTearDown(repo.tutup);
  repo.isiProgram(pid, programContohPanel(jenis: jenis, jenjang: jenjang));
  repo.isiPertemuan(pid, const []);
  final fungsi = FakeFungsiBimbel();
  if (hasil != null) fungsi.atur(Kontrak.callableKelolaProgram, hasil, aksi: Kontrak.aksiKelolaProgramKesiapan);
  return Suasana(repo, fungsi);
}

Future<void> tampil(
  WidgetTester tester,
  Suasana s, {
  void Function(String)? padaLangkah,
  double lebar = 1280,
  double tinggi = 900,
  double skala = 1.0,
}) async {
  tester.view.physicalSize = Size(lebar, tinggi);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = skala;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    ProviderScope(
      // Seperti ProviderScope aplikasi (main.dart): tanpa percobaan ulang otomatis. Tanpa ini Riverpod 3 mengulang pembacaan yang
      // gagal sesudah 200 ms, dan hitungan panggilan tes bergantung pada berapa lama `pumpAndSettle` berjalan.
      retry: (jumlah, galat) => null,
      overrides: overrideBimbel(repo: s.repo, fungsi: s.fungsi, uid: uidAdminContoh),
      child: MaterialApp(
        theme: buatTema(),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: PanelKesiapan(programId: pid, padaLangkah: padaLangkah ?? (_) {}),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  group('keadaan', () {
    testWidgets('siap: status siap terbit, ringkas (terlipat), bisa dibuka', (tester) async {
      final s = siapkan(hasilSiap());
      await tampil(tester, s);
      await tester.pumpAndSettle();
      expect(find.text('Kesiapan program'), findsOneWidget);
      expect(find.byKey(const Key('status-kesiapan')), findsOneWidget);
      expect(find.text('Siap terbit'), findsOneWidget);
      expect(find.byKey(const Key('hitungan-kesiapan')), findsNothing);
      expect(find.byKey(const Key('kesiapan-siap')), findsNothing);
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      await tester.tap(find.byKey(const Key('lipat-kesiapan')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('kesiapan-siap')), findsOneWidget);
      expect(find.text('Semua pemeriksaan sudah terpenuhi. Program siap diterbitkan.'), findsOneWidget);
      await tester.tap(find.byKey(const Key('lipat-kesiapan')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('kesiapan-siap')), findsNothing);
    });

    testWidgets('ada yang memblokir: terbuka, hitungan, butir blokir menonjol dengan ikon dan teks', (tester) async {
      final s = siapkan(hasilBlokir());
      await tampil(tester, s);
      await tester.pumpAndSettle();
      expect(find.text('Ada yang perlu diperbaiki'), findsOneWidget);
      expect(find.text('2 penghalang, 2 peringatan'), findsOneWidget);
      expect(find.textContaining('Harus diperbaiki: '), findsNWidgets(2));
      expect(find.textContaining('Sebaiknya diperbaiki: '), findsNWidgets(2));
      expect(find.textContaining('Pertemuan belum dibuat. Buat dulu di langkah Struktur.'), findsOneWidget);
      // Penanda tidak hanya warna: ikon penghalang di kepala dan tiap butir blokir.
      expect(find.byIcon(Icons.block), findsNWidgets(3));
      expect(find.byIcon(Icons.warning_amber_rounded), findsNWidgets(2));
      // Blokir lebih dulu daripada peringatan.
      final yTerblokir = tester.getTopLeft(find.textContaining('Pertemuan belum dibuat')).dy;
      final yPeringatan = tester.getTopLeft(find.textContaining('Ada pertemuan Fase 1')).dy;
      expect(yTerblokir, lessThan(yPeringatan));
    });

    testWidgets('hanya peringatan: tetap siap terbit tetapi ada peringatan', (tester) async {
      final s = siapkan(hasilPeringatan());
      await tampil(tester, s);
      await tester.pumpAndSettle();
      expect(find.text('Siap terbit, ada peringatan'), findsOneWidget);
      expect(find.text('1 peringatan'), findsOneWidget);
      expect(find.textContaining('Harus diperbaiki'), findsNothing);
      expect(find.textContaining('Sebaiknya diperbaiki: Ada pertemuan Fase 1'), findsOneWidget);
    });

    testWidgets('memuat: pesan kecil tanpa memblokir', (tester) async {
      final s = siapkan(null);
      final tahan = s.fungsi.tahan(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramKesiapan);
      await tampil(tester, s);
      expect(find.text('Memeriksa kesiapan program...'), findsOneWidget);
      tahan.complete(hasilSiap());
      await tester.pumpAndSettle();
      expect(find.text('Memeriksa kesiapan program...'), findsNothing);
      expect(find.text('Siap terbit'), findsOneWidget);
    });

    testWidgets('galat memuat: pesan kecil dengan Coba lagi yang memanggil ulang', (tester) async {
      final s = siapkan(null);
      s.fungsi.aturGalat(Kontrak.callableKelolaProgram, const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau), aksi: Kontrak.aksiKelolaProgramKesiapan);
      await tampil(tester, s);
      await tester.pumpAndSettle();
      expect(find.textContaining('Kesiapan program belum bisa diperiksa.'), findsOneWidget);
      expect(find.textContaining(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
      expect(find.byKey(const Key('coba-lagi-kesiapan')), findsOneWidget);
      expect(s.jumlahPanggilan, 1);
      s.fungsi.atur(Kontrak.callableKelolaProgram, hasilBlokir(), aksi: Kontrak.aksiKelolaProgramKesiapan);
      await tester.tap(find.byKey(const Key('coba-lagi-kesiapan')));
      await tester.pumpAndSettle();
      expect(s.jumlahPanggilan, 2);
      expect(find.textContaining('Kesiapan program belum bisa diperiksa.'), findsNothing);
      expect(find.text('Ada yang perlu diperbaiki'), findsOneWidget);
    });

    testWidgets('seminar: panel tidak tampil dan server tidak dipanggil', (tester) async {
      final s = siapkan(hasilBlokir(), jenis: JenisProgram.seminar);
      await tampil(tester, s);
      await tester.pumpAndSettle();
      expect(find.text('Kesiapan program'), findsNothing);
      expect(find.byKey(const Key('panel-kesiapan')), findsNothing);
      expect(find.byType(Card), findsNothing);
      expect(s.jumlahPanggilan, 0);
    });
  });

  // `kesiapan` di server tidak memuat jenjang, padahal tanpa jenjang program tidak bisa diterbitkan (A-164).
  group('jenjang belum dipilih', () {
    testWidgets('bimbel: ditambahkan sebagai penghalang walaupun server bilang siap', (tester) async {
      final dibuka = <String>[];
      final s = siapkan(hasilSiap(), jenjang: const []);
      await tampil(tester, s, padaLangkah: dibuka.add);
      await tester.pumpAndSettle();
      expect(find.text('Siap terbit'), findsNothing);
      expect(find.text('Ada yang perlu diperbaiki'), findsOneWidget);
      expect(find.textContaining('Pilih jenjang yang boleh mendaftar sebagai peserta sebelum program diterbitkan.'), findsOneWidget);
      final tombol = find.text('Perbaiki: Pendaftaran');
      await tester.ensureVisible(tombol);
      await tester.tap(tombol);
      expect(dibuka, ['pendaftaran']);
    });

    testWidgets('seminar: hanya peringatan jenjang, tanpa memanggil server', (tester) async {
      final dibuka = <String>[];
      final s = siapkan(null, jenis: JenisProgram.seminar, jenjang: const []);
      await tampil(tester, s, padaLangkah: dibuka.add);
      await tester.pumpAndSettle();
      expect(find.text('Kesiapan program'), findsNothing);
      expect(find.byKey(const Key('peringatan-jenjang')), findsOneWidget);
      expect(s.jumlahPanggilan, 0);
      await tester.tap(find.byKey(const Key('perbaiki-jenjang')));
      expect(dibuka, ['pendaftaran']);
    });

    test('staf bimbel wajib hanya bila periodenya diisi; staf seminar tidak pernah', () {
      final buka = DateTime.utc(2027);
      ProgramBimbel p(JenisProgram jenis) => ProgramBimbel(
        id: pid,
        jenis: jenis,
        aturanPerPeran: {
          PeranProgram.peserta: const AturanPeran(jenjang: ['sma']),
          PeranProgram.tentor: AturanPeran(buka: buka, tutup: buka.add(const Duration(days: 1))),
        },
      );
      expect(p(JenisProgram.bimbel).peranTanpaJenjang, [PeranProgram.tentor]);
      expect(p(JenisProgram.seminar).peranTanpaJenjang, isEmpty);
    });
  });

  group('aksi', () {
    testWidgets('tombol Perbaiki memanggil padaLangkah dengan nama langkah', (tester) async {
      final s = siapkan(hasilBlokir());
      final langkah = <String>[];
      await tampil(tester, s, padaLangkah: langkah.add);
      await tester.pumpAndSettle();
      expect(find.text('Perbaiki: Struktur'), findsOneWidget);
      expect(find.text('Perbaiki: Info'), findsOneWidget);
      expect(find.text('Perbaiki: Jadwal'), findsOneWidget);
      expect(find.text('Perbaiki: Penempatan'), findsOneWidget);
      await tester.tap(find.text('Perbaiki: Struktur'));
      await tester.tap(find.text('Perbaiki: Jadwal'));
      await tester.tap(find.text('Perbaiki: Penempatan'));
      await tester.tap(find.text('Perbaiki: Info'));
      expect(langkah, ['struktur', 'jadwal', 'penempatan', 'info']);
    });

    testWidgets('langkah tak dikenal dari server dialihkan ke info', (tester) async {
      final s = siapkan({
        'tahap': Kontrak.tahapKesiapanTerbit,
        'blokir': [butir('baru', 'Sesuatu yang baru.', 'langkahBaru')],
        'peringatan': <Object?>[],
      });
      final langkah = <String>[];
      await tampil(tester, s, padaLangkah: langkah.add);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Perbaiki: Info'));
      expect(langkah, ['info']);
    });

    testWidgets('Segarkan memanggil server lagi dan menonaktifkan tombol selama memuat', (tester) async {
      final s = siapkan(hasilBlokir());
      await tampil(tester, s);
      await tester.pumpAndSettle();
      expect(s.jumlahPanggilan, 1);
      final tahan = s.fungsi.tahan(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramKesiapan);
      await tester.ensureVisible(find.byKey(const Key('segarkan-kesiapan')));
      await tester.tap(find.byKey(const Key('segarkan-kesiapan')));
      await tester.pump();
      expect(s.jumlahPanggilan, 2);
      // Isi lama tetap tampil selama memuat ulang; tombol dinonaktifkan.
      expect(find.text('Memuat...'), findsOneWidget);
      expect(find.text('Ada yang perlu diperbaiki'), findsOneWidget);
      expect(tester.widget<TextButton>(find.byKey(const Key('segarkan-kesiapan'))).onPressed, isNull);
      tahan.complete(hasilSiap());
      await tester.pumpAndSettle();
      expect(find.text('Siap terbit'), findsOneWidget);
    });

    testWidgets('dimuat ulang otomatis saat jadwal pertemuan berubah', (tester) async {
      final s = siapkan(hasilBlokir());
      await tampil(tester, s);
      await tester.pumpAndSettle();
      expect(s.jumlahPanggilan, 1);
      s.repo.isiPertemuan(pid, [Pertemuan(id: 'A_pu_1', kelas: 'A', mapel: 'pu', fase: 1, mulai: DateTime.utc(2027, 3, 1, 1), selesai: DateTime.utc(2027, 3, 1, 3))]);
      await tester.pumpAndSettle();
      expect(s.jumlahPanggilan, 2);
      // Snapshot yang sama (tidak ada perubahan jadwal) tidak memicu panggilan baru.
      s.repo.isiPertemuan(pid, [Pertemuan(id: 'A_pu_1', kelas: 'A', mapel: 'pu', fase: 1, mulai: DateTime.utc(2027, 3, 1, 1), selesai: DateTime.utc(2027, 3, 1, 3), judul: 'Baru')]);
      await tester.pumpAndSettle();
      expect(s.jumlahPanggilan, 2);
      // Jadwal berubah lagi.
      s.repo.isiPertemuan(pid, [Pertemuan(id: 'A_pu_1', kelas: 'A', mapel: 'pu', fase: 1, mulai: DateTime.utc(2027, 3, 2, 1), selesai: DateTime.utc(2027, 3, 2, 3))]);
      await tester.pumpAndSettle();
      expect(s.jumlahPanggilan, 3);
    });

    testWidgets('dimuat ulang otomatis saat program diperbarui', (tester) async {
      final s = siapkan(hasilBlokir());
      await tampil(tester, s);
      await tester.pumpAndSettle();
      expect(s.jumlahPanggilan, 1);
      s.repo.isiProgram(
        pid,
        ProgramBimbel(id: pid, judul: 'Program Uji', pertemuanDibuat: true, diperbarui: DateTime.utc(2027, 1, 2)),
      );
      await tester.pumpAndSettle();
      expect(s.jumlahPanggilan, 2);
    });
  });

  group('empat ukuran dan dua skala teks', () {
    const ukuran = [(360.0, 640.0), (390.0, 844.0), (768.0, 1024.0), (1280.0, 800.0)];
    for (final (lebar, tinggi) in ukuran) {
      for (final skala in [1.0, 2.0]) {
        final nama = '${lebar.toInt()}x${tinggi.toInt()}, skala $skala';
        testWidgets('blokir dan peringatan, $nama', (tester) async {
          final s = siapkan(hasilBlokir());
          await tampil(tester, s, lebar: lebar, tinggi: tinggi, skala: skala);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('Ada yang perlu diperbaiki'), findsOneWidget);
          await tester.tap(find.byKey(const Key('lipat-kesiapan')));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });

        testWidgets('siap, $nama', (tester) async {
          final s = siapkan(hasilSiap());
          await tampil(tester, s, lebar: lebar, tinggi: tinggi, skala: skala);
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('lipat-kesiapan')));
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('kesiapan-siap')), findsOneWidget);
          expect(tester.takeException(), isNull);
        });

        testWidgets('galat memuat, $nama', (tester) async {
          final s = siapkan(null);
          s.fungsi.aturGalat(Kontrak.callableKelolaProgram, const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau), aksi: Kontrak.aksiKelolaProgramKesiapan);
          await tampil(tester, s, lebar: lebar, tinggi: tinggi, skala: skala);
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('coba-lagi-kesiapan')), findsOneWidget);
          expect(tester.takeException(), isNull);
        });

        testWidgets('memuat, $nama', (tester) async {
          final s = siapkan(null);
          s.fungsi.tahan(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramKesiapan);
          await tampil(tester, s, lebar: lebar, tinggi: tinggi, skala: skala);
          expect(find.text('Memeriksa kesiapan program...'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
