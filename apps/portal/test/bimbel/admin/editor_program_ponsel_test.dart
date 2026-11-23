import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/halaman/bimbel/admin/langkah_info.dart';
import 'package:portal/halaman/bimbel/admin/langkah_poin.dart';
import 'package:portal/halaman/bimbel/admin/panel_kesiapan.dart';

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import 'bantu_langkah.dart';

// Editor program di ponsel: header (status, spanduk, panel kesiapan) tidak boleh menyita layar sampai isian hampir tidak
// terlihat saat keyboard terbuka. Ponsel kecil 360 x 640 dengan keyboard sekitar 280 dp adalah kasus terburuknya.

/// Area isi langkah minimal yang masih nyaman untuk mengisi (dp).
const double _isiMin = 150;

Map<String, Object?> _butir(String kode, String pesan, String langkah) => {'kode': kode, 'pesan': pesan, 'langkah': langkah};

/// Hasil kesiapan dengan penghalang dan peringatan: panel terbuka dan tinggi.
Map<String, Object?> _kesiapanTinggi() => {
  'tahap': Kontrak.tahapKesiapanTerbit,
  'blokir': [
    _butir('pertemuanBelumDibuat', 'Pertemuan belum dibuat. Buat dulu di langkah Struktur.', 'struktur'),
    _butir('berakhirTidakSah', 'Tanggal berakhir belum diatur.', 'info'),
  ],
  'peringatan': [
    _butir('jadwalFase1Kosong', 'Ada pertemuan Fase 1 yang belum berjadwal.', 'jadwal'),
    _butir('slotTanpaTentor', 'Ada slot tanpa tentor atau fasilitator.', 'penempatan'),
  ],
};

FakeRepoBimbel _repo() {
  final p = programUbah();
  return FakeRepoBimbel()
    ..isiProgram(p.id, p)
    ..isiProgramAdmin([p])
    ..isiPertemuan(p.id, [])
    ..isiSlot(p.id, [])
    ..isiPendaftarProgram(p.id, [])
    ..isiMeet(p.id, []);
}

/// Buka editor dengan header setinggi mungkin: panel kesiapan terbuka berisi empat butir dan catatan server.
Future<FakeFungsiBimbel> _buka(WidgetTester tester, {String tab = 'info', double lebar = 360, double tinggi = 640, double skala = 1.0}) async {
  final fungsi = FakeFungsiBimbel()
    ..atur(Kontrak.callableKelolaProgram, _kesiapanTinggi(), aksi: Kontrak.aksiKelolaProgramKesiapan)
    ..atur(
      Kontrak.callableKelolaProgram,
      {'programId': idProgramContoh, 'peringatan': ['Pertemuan 3 jatuh di luar rentang fase baru.', 'Satu catatan lagi dari server supaya spanduknya tinggi.']},
      aksi: Kontrak.aksiKelolaProgramSimpan,
    );
  await pasangAdmin(tester, repo: _repo(), fungsi: fungsi, lokasi: '/admin/program/$idProgramContoh?tab=$tab', lebar: lebar, tinggi: tinggi, skala: skala);
  return fungsi;
}

/// Ubah satu isian lalu simpan supaya muncul spanduk catatan server, dan ubah lagi supaya "Belum disimpan" tampil.
Future<void> _munculkanSemuaSpanduk(WidgetTester tester) async {
  await isi(tester, find.widgetWithText(TextField, 'Poin hadir'), '30');
  await ketuk(tester, find.widgetWithText(FilledButton, 'Simpan'));
  await isi(tester, find.widgetWithText(TextField, 'Poin hadir'), '31');
}

void keyboardTerbuka(WidgetTester tester, double tinggi) {
  tester.view.viewInsets = FakeViewPadding(bottom: tinggi);
}

void main() {
  setUpAll(siapkanLokal);

  group('ponsel 360 x 640 dengan keyboard terbuka', () {
    testWidgets('header tertinggi: tanpa overflow dan area isi paling sedikit 150 dp', (tester) async {
      await _buka(tester, tab: 'poin');
      await _munculkanSemuaSpanduk(tester);
      expect(find.byType(PanelKesiapan), findsOneWidget);
      expect(find.textContaining('Tersimpan, dengan catatan dari server'), findsOneWidget);
      expect(find.text('Ada yang perlu diperbaiki'), findsOneWidget, reason: 'panel kesiapan terbuka (header tinggi)');

      keyboardTerbuka(tester, 280);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(LangkahPoin)).height, greaterThanOrEqualTo(_isiMin), reason: 'area isian tersisa cukup untuk mengetik');
    });

    testWidgets('langkah Info: isian judul tetap terlihat di atas keyboard', (tester) async {
      await _buka(tester);
      keyboardTerbuka(tester, 280);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(LangkahInfo)).height, greaterThanOrEqualTo(_isiMin));
      final judul = find.widgetWithText(TextField, 'Judul');
      await tester.ensureVisible(judul);
      await tester.pumpAndSettle();
      // Kolom berada di atas tepi keyboard (tinggi layar 640, keyboard 280).
      expect(tester.getBottomLeft(judul).dy, lessThanOrEqualTo(640 - 280));
    });

    testWidgets('keyboard ditutup: header lengkap muncul lagi', (tester) async {
      await _buka(tester, tab: 'poin');
      await _munculkanSemuaSpanduk(tester);
      keyboardTerbuka(tester, 280);
      await tester.pumpAndSettle();
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(find.textContaining('Tersimpan, dengan catatan dari server'), findsOneWidget);
      expect(find.text('Ada yang perlu diperbaiki'), findsOneWidget);
      expect(find.text('Belum disimpan'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('panel kesiapan disembunyikan, bukan dibuang: keadaan lipat bertahan dan datanya tidak dimuat ulang', (tester) async {
      final fungsi = await _buka(tester, tab: 'poin');
      final butir = find.textContaining('Harus diperbaiki: ');
      expect(butir, findsWidgets);
      await ketuk(tester, find.byKey(const Key('lipat-kesiapan')));
      expect(butir, findsNothing, reason: 'admin melipat panel');
      int panggilan() => fungsi.panggilanUntuk(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramKesiapan).length;
      final sebelum = panggilan();

      keyboardTerbuka(tester, 280);
      await tester.pumpAndSettle();
      expect(find.byType(PanelKesiapan), findsNothing, reason: 'tidak terlihat saat keyboard terbuka');
      expect(find.byType(PanelKesiapan, skipOffstage: false), findsOneWidget, reason: 'tetap hidup di belakang layar');

      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(find.byType(PanelKesiapan), findsOneWidget);
      expect(butir, findsNothing, reason: 'keadaan lipat tidak kembali ke bawaan');
      expect(panggilan(), sebelum, reason: 'kesiapan tidak diminta ulang ke server');
    });

    testWidgets('penanda "Belum disimpan" tetap terlihat selagi mengetik', (tester) async {
      await _buka(tester, tab: 'poin');
      await isi(tester, find.widgetWithText(TextField, 'Poin hadir'), '30');
      keyboardTerbuka(tester, 280);
      await tester.pumpAndSettle();
      expect(find.text('Belum disimpan'), findsWidgets);
    });

    for (final skala in [1.0, 2.0]) {
      testWidgets('skala teks $skala: tanpa overflow dan isi tetap terlihat', (tester) async {
        await _buka(tester, tab: 'poin', skala: skala);
        await _munculkanSemuaSpanduk(tester);
        keyboardTerbuka(tester, 280);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(tester.getSize(find.byType(LangkahPoin)).height, greaterThanOrEqualTo(_isiMin));
      });
    }
  });

  group('tanpa keyboard', () {
    testWidgets('layar lebar tidak berubah: header tetap lengkap', (tester) async {
      await _buka(tester, tab: 'poin', lebar: 1280, tinggi: 800);
      await _munculkanSemuaSpanduk(tester);
      keyboardTerbuka(tester, 280);
      await tester.pumpAndSettle();
      expect(find.textContaining('Tersimpan, dengan catatan dari server'), findsOneWidget, reason: 'layar lebar punya ruang, header tidak diciutkan');
      expect(tester.takeException(), isNull);
    });

    testWidgets('ponsel tanpa keyboard: header tetap lengkap', (tester) async {
      await _buka(tester, tab: 'poin', tinggi: 844, lebar: 390);
      await _munculkanSemuaSpanduk(tester);
      expect(find.textContaining('Tersimpan, dengan catatan dari server'), findsOneWidget);
      expect(find.text('Ada yang perlu diperbaiki'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
