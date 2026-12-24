import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/halaman/bimbel/admin/langkah_info.dart';
import 'package:portal/halaman/bimbel/admin/langkah_poin.dart';
import 'package:portal/halaman/bimbel/admin/panel_kesiapan.dart';
import 'package:portal/halaman/bimbel/admin/widget_program.dart';
import 'package:portal/widget/bilah_aksi.dart';

import '../bantu/bantu_telusur.dart';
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
Future<FakeFungsiBimbel> _buka(WidgetTester tester, {String tab = 'info', double lebar = 360, double tinggi = 640, double skala = 1.0, bool shell = false}) async {
  final fungsi = FakeFungsiBimbel()
    ..atur(Kontrak.callableKelolaProgram, _kesiapanTinggi(), aksi: Kontrak.aksiKelolaProgramKesiapan)
    ..atur(
      Kontrak.callableKelolaProgram,
      {'programId': idProgramContoh, 'peringatan': ['Pertemuan 3 jatuh di luar rentang fase baru.', 'Satu catatan lagi dari server supaya spanduknya tinggi.']},
      aksi: Kontrak.aksiKelolaProgramSimpan,
    );
  await pasangAdmin(tester, repo: _repo(), fungsi: fungsi, lokasi: '/admin/program/$idProgramContoh?tab=$tab', lebar: lebar, tinggi: tinggi, skala: skala, shell: shell);
  return fungsi;
}

/// Ubah satu isian lalu simpan supaya muncul spanduk catatan server, dan ubah lagi supaya "Belum disimpan" tampil. Lalu gulir
/// isi kembali ke paling atas: isi yang digulir turun menyembunyikan panel kesiapan.
Future<void> _munculkanSemuaSpanduk(WidgetTester tester) async {
  await isi(tester, find.widgetWithText(TextField, 'Poin hadir'), '30');
  await ketuk(tester, find.widgetWithText(FilledButton, 'Simpan'));
  await tutupPesan(tester); // Di atas bilah Simpan: di layar 360 x 640 dengan teks besar menutupi isi yang digulir.
  await isi(tester, find.widgetWithText(TextField, 'Poin hadir'), '31');
  await tester.drag(find.byType(LangkahPoin), const Offset(0, 3000));
  await tester.pumpAndSettle();
}

void keyboardTerbuka(WidgetTester tester, double tinggi) {
  tester.view.viewInsets = FakeViewPadding(bottom: tinggi);
}

void main() {
  setUpAll(siapkanLokal);

  // Editor memakai tata letak lain mulai lebar 900. Memutar tablet atau mengubah ukuran jendela tidak boleh membuang isian.
  for (final shell in [false, true]) {
    testWidgets('isian yang belum disimpan bertahan saat lebar melewati 900 (${shell ? 'dengan' : 'tanpa'} kerangka admin)', (tester) async {
      await _buka(tester, lebar: 768, tinggi: 1024, shell: shell);
      await isi(tester, find.widgetWithText(TextField, 'Judul'), 'Judul yang belum disimpan');
      expect(find.text('Belum disimpan'), findsWidgets);

      for (final ukuran in const [Size(1024, 768), Size(768, 1024)]) {
        tester.view.physicalSize = ukuran;
        await tester.pumpAndSettle();
        expect(find.widgetWithText(TextField, 'Judul yang belum disimpan'), findsOneWidget, reason: '$ukuran');
        expect(find.text('Tersimpan'), findsNothing, reason: '$ukuran');
        expect(find.text('Pindah langkah?'), findsNothing, reason: '$ukuran');
      }
      expect(tester.takeException(), isNull);
    });
  }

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
      expect(find.text('Belum disimpan'), findsWidgets);
      // Kolom yang difokus tadi digulir ke atas keyboard, jadi isi masih tergulir: panel kesiapan kembali di paling atas.
      await tester.drag(find.byType(LangkahPoin), const Offset(0, 3000));
      await tester.pumpAndSettle();
      expect(find.text('Ada yang perlu diperbaiki'), findsOneWidget);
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

    testWidgets('di dalam AdminShell (seperti aplikasi asli) keyboard tetap menciutkan header', (tester) async {
      await _buka(tester, tab: 'poin', shell: true);
      expect(find.byType(PanelKesiapan), findsOneWidget);

      keyboardTerbuka(tester, 280);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(PanelKesiapan), findsNothing, reason: 'Scaffold AdminShell membuang viewInsets; editor membacanya dari View');
      expect(tester.getSize(find.byType(LangkahPoin)).height, greaterThanOrEqualTo(_isiMin));

      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(find.byType(PanelKesiapan), findsOneWidget);
    });

    testWidgets('penanda "Belum disimpan" tetap terlihat selagi mengetik', (tester) async {
      await _buka(tester, tab: 'poin');
      await isi(tester, find.widgetWithText(TextField, 'Poin hadir'), '30');
      keyboardTerbuka(tester, 280);
      await tester.pumpAndSettle();
      expect(find.text('Belum disimpan'), findsWidgets);
    });

    testWidgets('tombol Simpan pindah ke baris status; bilah bawah hilang supaya isian tetap luas', (tester) async {
      final fungsi = await _buka(tester, tab: 'poin');
      final tombol = find.byKey(const Key('simpan-langkah'));
      expect(find.ancestor(of: tombol, matching: find.byType(BilahAksi)), findsOneWidget, reason: 'tanpa keyboard: bilah bawah');
      await isi(tester, find.widgetWithText(TextField, 'Poin hadir'), '30');
      keyboardTerbuka(tester, 280);
      await tester.pumpAndSettle();
      expect(tombol, findsOneWidget);
      expect(find.ancestor(of: tombol, matching: find.byType(BilahAksi)), findsNothing);
      expect(tester.getBottomLeft(tombol).dy, lessThan(tester.getTopLeft(find.byType(LangkahPoin)).dy), reason: 'di header, di atas isian');
      expect(tester.getSize(find.byType(LangkahPoin)).height, greaterThanOrEqualTo(_isiMin));
      await tester.tap(tombol);
      await tester.pumpAndSettle();
      expect(fungsi.panggilanUntuk(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramSimpan), hasLength(1));
      expect(tester.takeException(), isNull);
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

    testWidgets('ponsel: isi digulir turun menciutkan header, kembali ke atas membukanya lagi', (tester) async {
      await _buka(tester, lebar: 390, tinggi: 844, shell: true);
      expect(find.byType(PanelKesiapan), findsOneWidget);
      final tinggiIsi = tester.getSize(find.byType(LangkahInfo)).height;

      await tester.drag(find.byType(LangkahInfo), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(find.byType(PanelKesiapan), findsNothing, reason: 'panel kesiapan disembunyikan');
      expect(find.byType(PanelKesiapan, skipOffstage: false), findsOneWidget, reason: 'disembunyikan, bukan dibuang');
      expect(find.byType(LabelStatusProgram), findsOneWidget, reason: 'baris status tetap terlihat');
      expect(tester.getSize(find.byType(LangkahInfo)).height, greaterThan(tinggiIsi + 100));

      await tester.drag(find.byType(LangkahInfo), const Offset(0, 3000));
      await tester.pumpAndSettle();
      expect(find.byType(PanelKesiapan), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ponsel: spanduk catatan server sesudah Simpan tetap terlihat walau isi sudah digulir turun', (tester) async {
      await _buka(tester, tab: 'poin', lebar: 390, tinggi: 844, shell: true);
      await isi(tester, find.widgetWithText(TextField, 'Poin hadir'), '30');
      await tester.drag(find.byType(LangkahPoin), const Offset(0, -300));
      await tester.pumpAndSettle();
      await ketuk(tester, find.widgetWithText(FilledButton, 'Simpan'));
      expect(find.byType(PanelKesiapan), findsNothing);
      expect(find.textContaining('Tersimpan, dengan catatan dari server'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('layar lebar: menggulir isi tidak menciutkan header', (tester) async {
      await _buka(tester, lebar: 1280, tinggi: 800);
      await tester.drag(find.byType(LangkahInfo), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(find.byType(PanelKesiapan), findsOneWidget);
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
