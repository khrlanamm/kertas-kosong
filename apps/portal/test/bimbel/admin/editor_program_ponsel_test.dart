import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_kabar.dart';
import 'package:portal/data/bimbel/model_program.dart' show ProgramBimbel;
import 'package:portal/halaman/bimbel/admin/langkah_info.dart';
import 'package:portal/halaman/bimbel/admin/langkah_poin.dart';
import 'package:portal/halaman/bimbel/admin/langkah_struktur.dart';
import 'package:portal/halaman/bimbel/admin/panel_kesiapan.dart';
import 'package:portal/halaman/bimbel/admin/widget_program.dart';
import 'package:portal/widget/bilah_aksi.dart';
import 'package:portal/widget/tab_bagian.dart';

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

FakeRepoBimbel _repo([ProgramBimbel? program]) {
  final p = program ?? programUbah();
  return FakeRepoBimbel()
    ..isiProgram(p.id, p)
    ..isiProgramAdmin([p])
    ..isiPertemuan(p.id, [])
    ..isiSlot(p.id, [])
    ..isiPendaftarProgram(p.id, [])
    ..isiMeet(p.id, [])
    ..isiKampanye(p.id, [])
    ..isiKabarProgramAdmin(p.id, []);
}

/// Ruang isi langkah di antara header dan tepi bawah editor, apa pun langkahnya.
double _tinggiIsi(WidgetTester tester) => tester.getSize(find.byType(InfoLangkah)).height;

final Finder _tombolSimpan = find.byKey(const Key('simpan-langkah'));

/// Buka editor dengan header setinggi mungkin: panel kesiapan terbuka berisi empat butir dan catatan server.
Future<FakeFungsiBimbel> _buka(
  WidgetTester tester, {
  String tab = 'info',
  double lebar = 360,
  double tinggi = 640,
  double skala = 1.0,
  bool shell = false,
  FakeRepoBimbel? repo,
  String programId = idProgramContoh,
}) async {
  final fungsi = FakeFungsiBimbel()
    ..atur(Kontrak.callableKelolaProgram, _kesiapanTinggi(), aksi: Kontrak.aksiKelolaProgramKesiapan)
    ..atur(
      Kontrak.callableKelolaProgram,
      {'programId': idProgramContoh, 'peringatan': ['Pertemuan 3 jatuh di luar rentang fase baru.', 'Satu catatan lagi dari server supaya spanduknya tinggi.']},
      aksi: Kontrak.aksiKelolaProgramSimpan,
    );
  // Langkah Sertifikat memuat calon dan daftar sertifikatnya sendiri.
  fungsi
    ..atur(Kontrak.callableKelolaKabar, {'jenis': 'bimbel', 'terpotong': false, 'calon': <Object?>[]}, aksi: Kontrak.aksiKelolaKabarSertifikatCalon)
    ..atur(Kontrak.callableKelolaKabar, {'terpotong': false, 'sertifikat': <Object?>[]}, aksi: Kontrak.aksiKelolaKabarSertifikatDaftar);
  await pasangAdmin(tester, repo: repo ?? _repo(), fungsi: fungsi, lokasi: '/admin/program/$programId?tab=$tab', lebar: lebar, tinggi: tinggi, skala: skala, shell: shell);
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
      expect(find.textContaining('Tersimpan, dengan catatan:'), findsOneWidget);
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
      expect(find.textContaining('Tersimpan, dengan catatan:'), findsOneWidget);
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

  // Ponsel yang diputar: tingginya tinggal 300 sampai 430 dp, dan ponsel besar (915 dan 932) memakai susunan layar lebar.
  group('ponsel mendatar (A-211)', () {
    // Langkah, dengan satu isian dan nilai barunya untuk langkah yang punya tombol Simpan.
    const langkah = {
      'info': ('Judul', 'Judul baru'),
      'struktur': ('Nama mapel 1', 'Penalaran baru'),
      'pendaftaran': ('Kuota peserta (1 sampai 300)', '30'),
      'poin': ('Poin hadir', '30'),
      'sertifikat': ('Templat nomor', '{n}/K3/2027'),
      'pemantauan': null,
      'kabar': null,
      'penempatan': null,
    };

    for (final (lebar, tinggi) in const [(844.0, 390.0), (844.0, 340.0), (740.0, 300.0), (667.0, 320.0), (932.0, 430.0), (915.0, 360.0)]) {
      testWidgets('$lebar x $tinggi: isi langkah terlihat dan Simpan bisa ditekan', (tester) async {
        for (final MapEntry(key: tab, value: isian) in langkah.entries) {
          final fungsi = await _buka(tester, tab: tab, lebar: lebar, tinggi: tinggi, shell: true);
          expect(tester.takeException(), isNull, reason: tab);
          expect(_tinggiIsi(tester), greaterThanOrEqualTo(120), reason: tab);
          expect(find.byType(NavigationBar), findsNothing, reason: tab);
          if (isian == null) continue;
          final (kolom, nilai) = isian;
          await isi(tester, find.widgetWithText(TextField, kolom), nilai);
          expect(_tombolSimpan.hitTestable(), findsOneWidget, reason: tab);
          expect(find.text('Belum disimpan').hitTestable(), findsWidgets, reason: tab);
          await tester.tap(_tombolSimpan);
          await tester.pumpAndSettle();
          expect(fungsi.panggilanUntuk(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramSimpan), hasLength(1), reason: tab);
          expect(tester.takeException(), isNull, reason: '$tab, sesudah simpan');
          await tutupPesan(tester);
        }
      });
    }

    testWidgets('spanduk perubahan orang lain tetap tampil dengan tombol Muat ulang', (tester) async {
      final repo = _repo();
      await _buka(tester, tab: 'poin', lebar: 844, tinggi: 390, shell: true, repo: repo);
      final p = programUbah(timpa: {'diperbarui': ts(DateTime.utc(2027, 1, 2, 9)), 'diperbaruiOleh': 'uid-admin-lain'});
      repo.isiProgram(p.id, p);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(OutlinedButton, 'Muat ulang').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(_tinggiIsi(tester), greaterThanOrEqualTo(120));
    });

    for (final (lebar, tinggi, keyboard) in const [(844.0, 390.0, 200.0), (844.0, 340.0, 180.0), (915.0, 412.0, 200.0)]) {
      testWidgets('$lebar x $tinggi sambil mengetik: kolomnya terlihat di atas keyboard', (tester) async {
        await _buka(tester, tab: 'poin', lebar: lebar, tinggi: tinggi, shell: true);
        final kolom = find.widgetWithText(TextField, 'Poin hadir');
        await isi(tester, kolom, '30');
        keyboardTerbuka(tester, keyboard);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(kolom);
        await tester.pumpAndSettle();
        expect(kolom.hitTestable(), findsOneWidget);
        expect(tester.getBottomLeft(kolom).dy, lessThanOrEqualTo(tinggi - keyboard));
        expect(_tombolSimpan.hitTestable(), findsOneWidget);

        tester.view.resetViewInsets();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(const ValueKey('langkah-poin')).hitTestable(), findsOneWidget, reason: 'deretan langkah kembali di tempatnya');
      });
    }

    testWidgets('skala teks 2: tanpa overflow, dan Simpan bisa ditekan, juga sambil mengetik', (tester) async {
      for (final (lebar, tinggi) in const [(844.0, 390.0), (667.0, 320.0), (911.0, 433.0)]) {
        await _buka(tester, tab: 'poin', lebar: lebar, tinggi: tinggi, skala: 2, shell: true);
        await isi(tester, find.widgetWithText(TextField, 'Poin hadir'), '30');
        for (final keyboard in [0.0, 170.0]) {
          keyboardTerbuka(tester, keyboard);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '$lebar x $tinggi, keyboard $keyboard');
          expect(_tombolSimpan.hitTestable(), findsOneWidget, reason: '$lebar x $tinggi, keyboard $keyboard');
        }
        tester.view.resetViewInsets();
      }
    });

    testWidgets('memutar ponsel tidak membuang isian; di dalam program menu bawah tidak tampil di kedua posisi', (tester) async {
      await _buka(tester, lebar: 390, tinggi: 844, shell: true);
      await isi(tester, find.widgetWithText(TextField, 'Judul'), 'Judul yang belum disimpan');
      for (final ukuran in const [Size(844, 390), Size(390, 844)]) {
        tester.view.physicalSize = ukuran;
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$ukuran');
        expect(find.widgetWithText(TextField, 'Judul yang belum disimpan'), findsOneWidget, reason: '$ukuran');
        expect(find.text('Belum disimpan'), findsWidgets, reason: '$ukuran');
        expect(find.byType(NavigationBar), findsNothing, reason: '$ukuran');
      }
    });

    // Jendela laptop yang diperbesar 150 persen juga selebar dan sependek ini, dan tidak bisa diputar.
    testWidgets('911 x 433 (susunan layar lebar): panel kesiapan tetap ada di atas isian', (tester) async {
      await _buka(tester, tab: 'poin', lebar: 911, tinggi: 433, shell: true);
      expect(find.byKey(const Key('lipat-kesiapan')).hitTestable(), findsOneWidget);
      expect(_tinggiIsi(tester), greaterThanOrEqualTo(_isiMin));
      expect(_tombolSimpan.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    // Ruangnya tidak cukup untuk panel di atas isian. Jendela laptop yang diperbesar 200 persen dan ponsel kecil yang tegak tidak
    // bisa diputar untuk memunculkannya.
    group('panel kesiapan di layar pendek yang sempit (A-211)', () {
      final tombol = find.byKey(const Key('buka-kesiapan'));

      for (final (lebar, tinggi, skala) in const [(844.0, 390.0, 1.0), (740.0, 300.0, 1.0), (683.0, 325.0, 1.0), (320.0, 454.0, 1.0), (667.0, 320.0, 2.0), (320.0, 454.0, 2.0)]) {
        testWidgets('$lebar x $tinggi, skala teks $skala: dibuka dari bilah atas, dan tombolnya membuka langkahnya', (tester) async {
          final fungsi = await _buka(tester, tab: 'poin', lebar: lebar, tinggi: tinggi, skala: skala, shell: true);
          expect(find.byType(PanelKesiapan), findsNothing);
          expect(tombol.hitTestable(), findsOneWidget);
          expect(find.byTooltip('Kesiapan program, 4 butir'), findsOneWidget);
          int panggilan() => fungsi.panggilanUntuk(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramKesiapan).length;
          final awal = panggilan();
          await ketuk(tester, tombol);
          expect(tester.takeException(), isNull);
          expect(panggilan(), awal + 1, reason: 'diperiksa ulang saat dibuka, sama dengan panel yang dibuka dari terlipat');
          expect(find.byType(PanelKesiapan), findsOneWidget);
          expect(find.textContaining('Pertemuan belum dibuat. Buat dulu di langkah Struktur.'), findsOneWidget);
          final buka = find.byKey(const Key('buka-langkah-struktur'));
          await tester.ensureVisible(buka);
          await tester.pumpAndSettle();
          expect(buka.hitTestable(), findsOneWidget);
          await tester.tap(buka);
          await tester.pumpAndSettle();
          expect(find.byType(LangkahStruktur), findsOneWidget);
          expect(find.byType(PanelKesiapan), findsNothing, reason: 'jendelanya tertutup');
          expect(tester.takeException(), isNull);
        });
      }

      testWidgets('ditutup dengan tombol Tutup, dan isian yang belum disimpan tetap ada', (tester) async {
        await _buka(tester, tab: 'poin', lebar: 844, tinggi: 390, shell: true);
        await isi(tester, find.widgetWithText(TextField, 'Poin hadir'), '30');
        await ketuk(tester, tombol);
        await ketuk(tester, find.byTooltip('Tutup'));
        expect(find.byType(PanelKesiapan), findsNothing);
        expect(find.widgetWithText(TextField, '30'), findsWidgets);
        expect(find.text('Belum disimpan'), findsWidgets);
      });

      testWidgets('tidak ada selagi panelnya sudah tampil di atas isian, dan di program selesai', (tester) async {
        for (final (lebar, tinggi) in const [(390.0, 844.0), (911.0, 433.0), (1280.0, 800.0)]) {
          await _buka(tester, tab: 'poin', lebar: lebar, tinggi: tinggi, shell: true);
          expect(tombol, findsNothing, reason: '$lebar x $tinggi');
        }
        await _buka(tester, tab: 'poin', lebar: 844, tinggi: 390, shell: true, repo: _repo(programUbah(timpa: {'status': 'selesai'})));
        expect(tombol, findsNothing, reason: 'selesai');
      });

      testWidgets('seminar: hanya bila ada peran tanpa jenjang', (tester) async {
        const nama = 'seminar lama dengan kuota besar';
        // Peserta tanpa jenjang yang dipilih: satu-satunya butir kesiapan seminar.
        final tanpaJenjang = programUbah(nama: nama);
        final lengkap = programUbah(nama: nama, timpa: {'pendaftaran': {'peserta': {'jenjang': ['sma']}}});
        expect(tanpaJenjang.peranTanpaJenjang, isNotEmpty);
        expect(lengkap.peranTanpaJenjang, isEmpty);
        await _buka(tester, lebar: 844, tinggi: 390, shell: true, repo: _repo(lengkap), programId: lengkap.id);
        expect(tombol, findsNothing);
        await _buka(tester, lebar: 844, tinggi: 390, shell: true, repo: _repo(tanpaJenjang), programId: tanpaJenjang.id);
        await ketuk(tester, tombol);
        await ketuk(tester, find.byKey(const Key('perbaiki-jenjang')));
        expect(find.byKey(const Key('perbaiki-jenjang')), findsNothing);
        expect(find.text('Pendaftaran Peserta'), findsWidgets);
      });
    });

    // Editor satu kabar dan satu kampanye punya bilah tombol (dan tab) sendiri di atas isiannya.
    group('editor kabar dan editor kampanye (A-211)', () {
      final survei = Kabar(
        id: 'survei',
        programId: idProgramContoh,
        judul: 'Survei kepuasan',
        jenis: JenisKabar.formulir,
        mulai: DateTime.utc(2027, 3, 25),
        formulir: const FormulirKabar(pertanyaan: [PertanyaanKabar(id: 'saran', label: 'Saran', maks: 300)]),
      );
      final editor = <String, (String, Future<void> Function(WidgetTester), String)>{
        'kabar berformulir yang sudah tersimpan': ('kabar', (t) => ketuk(t, find.text('Survei kepuasan')), 'Judul'),
        'kabar baru': ('kabar', (t) => ketuk(t, find.text('Buat kabar')), 'Judul'),
        'kampanye baru': ('hadiah', (t) => ketuk(t, find.text('Buat kampanye')), 'Judul kampanye'),
      };

      for (final MapEntry(key: nama, value: (tab, buka, label)) in editor.entries) {
        for (final (lebar, tinggi, keyboard) in const [(844.0, 340.0, 180.0), (844.0, 390.0, 200.0), (915.0, 412.0, 200.0), (360.0, 640.0, 280.0)]) {
          testWidgets('$nama, $lebar x $tinggi sambil mengetik: kolomnya terlihat utuh di atas keyboard', (tester) async {
            await _buka(tester, tab: tab, lebar: lebar, tinggi: tinggi, shell: true, repo: _repo()..isiKabarProgramAdmin(idProgramContoh, [survei]));
            await buka(tester);
            final kolom = find.widgetWithText(TextField, label);
            await isi(tester, kolom, 'Judul yang sedang diketik');
            keyboardTerbuka(tester, keyboard);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            await tester.ensureVisible(kolom);
            await tester.pumpAndSettle();
            final ruang = tester.getRect(find.ancestor(of: kolom, matching: find.byType(Scrollable)).first);
            final kotak = tester.getRect(kolom);
            expect(ruang.height, greaterThanOrEqualTo(80), reason: 'ruang isian di atas keyboard');
            expect(kotak.top, greaterThanOrEqualTo(ruang.top));
            expect(kotak.bottom, lessThanOrEqualTo(ruang.bottom));
            expect(ruang.bottom, lessThanOrEqualTo(tinggi - keyboard));
            expect(tester.widget<TextField>(kolom).controller!.text, 'Judul yang sedang diketik');

            tester.view.resetViewInsets();
            await tester.pumpAndSettle();
            expect(tester.widget<TextField>(kolom).controller!.text, 'Judul yang sedang diketik', reason: 'isian tidak dibangun ulang');
            expect(tester.takeException(), isNull);
          });
        }
      }

      testWidgets('layar biasa: bilah dan tabnya tetap di atas saat isiannya digulir', (tester) async {
        await _buka(tester, tab: 'kabar', lebar: 390, tinggi: 844, shell: true, repo: _repo()..isiKabarProgramAdmin(idProgramContoh, [survei]));
        await ketuk(tester, find.text('Survei kepuasan'));
        await tester.drag(find.widgetWithText(TextField, 'Judul'), const Offset(0, -500));
        await tester.pumpAndSettle();
        expect(find.widgetWithText(TextButton, 'Daftar kabar').hitTestable(), findsOneWidget);
        expect(find.byType(TabBagian).hitTestable(), findsOneWidget);
      });
    });

    testWidgets('daftar program tetap punya menu bawah', (tester) async {
      await pasangAdmin(tester, repo: _repo(), lokasi: '/admin/program', lebar: 844, tinggi: 390, shell: true);
      expect(find.byType(NavigationBar), findsOneWidget);
    });
  });

  testWidgets('ponsel 360 x 640: menu bawah menyingkir di dalam program, dan kembali di daftar program (A-211)', (tester) async {
    await _buka(tester, tab: 'pendaftaran', shell: true);
    expect(find.byType(NavigationBar), findsNothing);
    await tester.drag(find.byType(InfoLangkah), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(find.byType(PanelKesiapan), findsNothing, reason: 'panel kesiapan menyingkir begitu isi digulir');
    expect(_tinggiIsi(tester), greaterThanOrEqualTo(400));
    expect(_tombolSimpan.hitTestable(), findsOneWidget);
    await ketuk(tester, find.byType(BackButton));
    expect(find.text('Bimbel UTBK Angkatan Contoh'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  group('tanpa keyboard', () {
    testWidgets('layar lebar tidak berubah: header tetap lengkap', (tester) async {
      await _buka(tester, tab: 'poin', lebar: 1280, tinggi: 800);
      await _munculkanSemuaSpanduk(tester);
      keyboardTerbuka(tester, 280);
      await tester.pumpAndSettle();
      expect(find.textContaining('Tersimpan, dengan catatan:'), findsOneWidget, reason: 'layar lebar punya ruang, header tidak diciutkan');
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
      expect(find.textContaining('Tersimpan, dengan catatan:'), findsOneWidget);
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
      expect(find.textContaining('Tersimpan, dengan catatan:'), findsOneWidget);
      expect(find.text('Ada yang perlu diperbaiki'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
