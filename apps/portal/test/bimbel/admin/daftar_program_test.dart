import 'dart:ui' show SemanticsAction, Tristate;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import '../rute/bantu_rute.dart' show RiwayatPeramban;
import 'bantu_langkah.dart';
import '../bantu/bantu_telusur.dart';

void main() {
  setUpAll(siapkanLokal);

  testWidgets('memuat: indikator dan pesan tampil selama data belum datang', (tester) async {
    final repo = FakeRepoBimbel();
    await pasangAdmin(tester, repo: repo, tunggu: false);
    expect(find.text('Memuat program'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('kosong: pesan dan tombol Program baru', (tester) async {
    final repo = FakeRepoBimbel()..isiProgramAdmin([]);
    await pasangAdmin(tester, repo: repo);
    expect(find.text('Belum ada program'), findsOneWidget);
    expect(find.text('Program baru'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('galat: pesan Indonesia dan Coba lagi memuat ulang', (tester) async {
    final repo = FakeRepoBimbel()..gagal(KunciRepo.programAdmin, const GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.'));
    await pasangAdmin(tester, repo: repo);
    expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
    expect(find.text('Coba lagi'), findsOneWidget);
    // Coba lagi berlangganan ulang; selama sumber masih gagal, galat yang sama tampil lagi tanpa melempar.
    await ketuk(tester, find.text('Coba lagi'));
    expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
    repo.isiProgramAdmin([programContoh()]);
    await tester.pumpAndSettle();
    expect(find.text('Bimbel UTBK Angkatan Contoh'), findsOneWidget);
    expect(find.text('Coba lagi'), findsNothing);
  });

  testWidgets('berisi: kartu menampilkan judul, jenis, status, penanda Uji, dan ringkasan', (tester) async {
    final lama = programUbah(id: 'prog-lama', timpa: {'judul': 'Program lama', 'dibuat': ts(DateTime.utc(2026, 1, 1)), 'uji': false, 'status': 'draf'});
    final baru = programUbah(id: 'prog-baru', timpa: {'judul': 'Program baru uji', 'dibuat': ts(DateTime.utc(2027, 1, 1)), 'jumlahPendaftar': 12, 'jumlahTentor': 3, 'jumlahFasilitator': 2});
    final seminar = programSeminar();
    final repo = FakeRepoBimbel()..isiProgramAdmin([lama, baru, seminar]);
    // Daftar dibangun malas dan kepala saringan menambah tinggi: layar tinggi supaya ketiga kartu terlihat sekaligus.
    await pasangAdmin(tester, repo: repo, tinggi: 1600);
    expect(find.text('Program baru uji'), findsOneWidget);
    expect(find.text('Program lama'), findsOneWidget);
    expect(find.text('Terbit'), findsWidgets);
    expect(find.text('Draf'), findsWidgets);
    expect(find.text('Uji'), findsOneWidget);
    expect(find.text('Bimbel'), findsWidgets);
    expect(find.text('Seminar'), findsOneWidget);
    expect(find.text('2 kelas · 7 mapel · 3 fase'), findsWidgets);
    expect(find.text('12 pendaftar, 3 tentor, 2 fasilitator'), findsOneWidget);
    expect(find.textContaining('Fase 1 Maret 2027 sampai 11 April 2027'), findsWidgets);
    // Urutan terbaru dulu: program baru di atas program lama.
    expect(tester.getTopLeft(find.text('Program baru uji')).dy, lessThan(tester.getTopLeft(find.text('Program lama')).dy));
  });

  testWidgets('buka program lewat kartu membawa ke editor', (tester) async {
    final repo = FakeRepoBimbel()
      ..isiProgramAdmin([programContoh()])
      ..isiProgram(idProgramContoh, programContoh());
    final fungsi = fungsiEditor();
    final router = await pasangAdmin(tester, repo: repo, fungsi: fungsi);
    expect(fungsi.kunciPanggilan, isEmpty, reason: 'daftar program tidak memanggil callable apa pun');
    await ketuk(tester, find.text('Bimbel UTBK Angkatan Contoh'));
    expect(router.state.uri.path, '/admin/program/$idProgramContoh');
    // Membuka editor hanya membaca kesiapan; tidak ada simpan atau aksi lain.
    expect(fungsi.kunciPanggilan.toSet(), {'${Kontrak.callableKelolaProgram}.${Kontrak.aksiKelolaProgramKesiapan}'});
  });

  testWidgets('pembaca layar: Buka menyebut programnya, dan kartunya bukan tombol (A-205)', (tester) async {
    final semantik = tester.ensureSemantics();
    final repo = FakeRepoBimbel()
      ..isiProgramAdmin([programContoh(), programUbah(id: 'prog-lama', timpa: {'judul': 'Program lama'})])
      ..isiProgram('prog-lama', programContoh());
    final router = await pasangAdmin(tester, repo: repo, fungsi: fungsiEditor(), tinggi: 1600);
    periksaNamaTombol(['Buka Bimbel UTBK Angkatan Contoh', 'Buka Program lama', 'Menu program Program lama']);
    final kartu = tester.getSemantics(find.text('Program lama')).getSemanticsData();
    expect(kartu.hasAction(SemanticsAction.tap), isFalse);
    expect(kartu.flagsCollection.isFocused, Tristate.none, reason: 'bukan perhentian Tab');

    // Kartunya tetap bisa diketuk di mana saja.
    await tester.tapAt(tester.getTopLeft(find.ancestor(of: find.text('Program lama'), matching: find.byType(Card)).first) + const Offset(12, 80));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/admin/program/prog-lama');
    semantik.dispose();
  });

  testWidgets('dialog Program baru: judul wajib, lalu memanggil simpan dan membuka editor', (tester) async {
    final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaProgram, {'programId': 'prog-baru-1'}, aksi: Kontrak.aksiKelolaProgramSimpan);
    final repo = FakeRepoBimbel()
      ..isiProgramAdmin([])
      ..isiProgram('prog-baru-1', programDraf());
    final router = await pasangAdmin(tester, repo: repo, fungsi: fungsi);
    await ketuk(tester, find.widgetWithText(FilledButton, 'Program baru'));
    expect(find.text('Program uji coba (bisa dihapus bersih)'), findsOneWidget);

    // Tanpa judul: galat, tidak memanggil server.
    await ketuk(tester, find.widgetWithText(FilledButton, 'Buat'));
    expect(find.textContaining('Judul harus 1 sampai 120 karakter'), findsOneWidget);
    expect(fungsi.panggilanUntuk(Kontrak.callableKelolaProgram), isEmpty);

    await isi(tester, find.widgetWithText(TextField, 'Judul'), 'Bimbel Ayo Kuliah 2027');
    await ketuk(tester, find.text('Program uji coba (bisa dihapus bersih)'));
    await ketuk(tester, find.widgetWithText(FilledButton, 'Buat'));

    final panggilan = fungsi.panggilanUntuk(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramSimpan);
    expect(panggilan, hasLength(1));
    expect(panggilan.single.data['jenis'], 'bimbel');
    expect(panggilan.single.data['perubahan'], {'judul': 'Bimbel Ayo Kuliah 2027', 'uji': true, 'konsultasi': false});
    expect(panggilan.single.data.containsKey('programId'), isFalse);
    expect(router.state.uri.path, '/admin/program/prog-baru-1');
  });

  testWidgets('dialog Program baru: seminar dikirim sebagai jenis seminar', (tester) async {
    final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaProgram, {'programId': 'sem-1'}, aksi: Kontrak.aksiKelolaProgramSimpan);
    final repo = FakeRepoBimbel()
      ..isiProgramAdmin([])
      ..isiProgram('sem-1', programSeminar());
    await pasangAdmin(tester, repo: repo, fungsi: fungsi);
    await ketuk(tester, find.widgetWithText(FilledButton, 'Program baru'));
    await ketuk(tester, find.text('Seminar'));
    await isi(tester, find.widgetWithText(TextField, 'Judul'), 'Seminar Ayo Kuliah 2027');
    await ketuk(tester, find.widgetWithText(FilledButton, 'Buat'));
    final p = fungsi.panggilanUntuk(Kontrak.callableKelolaProgram).single;
    expect(p.data['jenis'], 'seminar');
    expect((p.data['perubahan'] as Map)['uji'], false);
  });

  testWidgets('dialog Program baru: Konsultasi Jurusan untuk bimbel dan ikut dikirim', (tester) async {
    final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaProgram, {'programId': 'prog-baru-1'}, aksi: Kontrak.aksiKelolaProgramSimpan);
    final repo = FakeRepoBimbel()
      ..isiProgramAdmin([])
      ..isiProgram('prog-baru-1', programDraf());
    await pasangAdmin(tester, repo: repo, fungsi: fungsi);
    await ketuk(tester, find.widgetWithText(FilledButton, 'Program baru'));
    final kotak = find.widgetWithText(CheckboxListTile, 'Aktifkan Konsultasi Jurusan');
    expect(kotak, findsOneWidget);
    expect(find.textContaining('Anggota yang diterima'), findsOneWidget);
    await ketuk(tester, kotak);
    await isi(tester, find.widgetWithText(TextField, 'Judul'), 'Bimbel Ayo Kuliah 2027');
    await ketuk(tester, find.widgetWithText(FilledButton, 'Buat'));
    final p = fungsi.panggilanUntuk(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramSimpan).single;
    expect(p.data['jenis'], 'bimbel');
    expect(p.data['perubahan'], {'judul': 'Bimbel Ayo Kuliah 2027', 'uji': false, 'konsultasi': true});
  });

  testWidgets('dialog Program baru: seminar juga bisa membuka Konsultasi Jurusan (A-179)', (tester) async {
    final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaProgram, {'programId': 'sem-1'}, aksi: Kontrak.aksiKelolaProgramSimpan);
    final repo = FakeRepoBimbel()
      ..isiProgramAdmin([])
      ..isiProgram('sem-1', programSeminar());
    await pasangAdmin(tester, repo: repo, fungsi: fungsi);
    await ketuk(tester, find.widgetWithText(FilledButton, 'Program baru'));
    await ketuk(tester, find.text('Seminar'));
    final kotak = find.widgetWithText(CheckboxListTile, 'Aktifkan Konsultasi Jurusan');
    expect(kotak, findsOneWidget);
    expect(find.textContaining('Peserta seminar yang diterima'), findsOneWidget);
    await ketuk(tester, kotak);
    await isi(tester, find.widgetWithText(TextField, 'Judul'), 'Seminar Ayo Kuliah 2027');
    await ketuk(tester, find.widgetWithText(FilledButton, 'Buat'));
    final p = fungsi.panggilanUntuk(Kontrak.callableKelolaProgram).single;
    expect(p.data['jenis'], 'seminar');
    expect(p.data['perubahan'], {'judul': 'Seminar Ayo Kuliah 2027', 'uji': false, 'konsultasi': true});
  });

  testWidgets('dialog Program baru: tanpa centang, konsultasi dikirim false', (tester) async {
    final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaProgram, {'programId': 'sem-1'}, aksi: Kontrak.aksiKelolaProgramSimpan);
    final repo = FakeRepoBimbel()
      ..isiProgramAdmin([])
      ..isiProgram('sem-1', programSeminar());
    await pasangAdmin(tester, repo: repo, fungsi: fungsi);
    await ketuk(tester, find.widgetWithText(FilledButton, 'Program baru'));
    await ketuk(tester, find.text('Seminar'));
    await isi(tester, find.widgetWithText(TextField, 'Judul'), 'Seminar Ayo Kuliah 2027');
    await ketuk(tester, find.widgetWithText(FilledButton, 'Buat'));
    expect(fungsi.panggilanUntuk(Kontrak.callableKelolaProgram).single.data['perubahan'], {'judul': 'Seminar Ayo Kuliah 2027', 'uji': false, 'konsultasi': false});
  });

  testWidgets('dialog Program baru: galat server ditampilkan dan dialog tetap terbuka', (tester) async {
    final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableKelolaProgram, const GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.'));
    final repo = FakeRepoBimbel()..isiProgramAdmin([]);
    await pasangAdmin(tester, repo: repo, fungsi: fungsi);
    await ketuk(tester, find.widgetWithText(FilledButton, 'Program baru'));
    await isi(tester, find.widgetWithText(TextField, 'Judul'), 'Judul sah');
    await ketuk(tester, find.widgetWithText(FilledButton, 'Buat'));
    expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Buat'), findsOneWidget);
  });

  // Id program dibuat server: mengulang sesudah jawabannya hilang bisa membuat program kedua yang sama.
  group('jawaban server hilang: periksa daftar dulu sebelum mengulang (A-211)', () {
    const mungkinSudah = 'Server tidak menjawab. Programnya mungkin sudah dibuat. Tekan Batal, lalu periksa daftar program sebelum membuatnya lagi.';
    const galat = [
      (GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau), mungkinSudah),
      (GalatBimbel(kode: 'deadline-exceeded', pesan: GalatBimbel.pesanTakTerjangkau), mungkinSudah),
      (GalatBimbel(kode: 'invalid-argument', pesan: 'Judul program sudah dipakai.'), 'Judul program sudah dipakai.'),
    ];

    for (final (g, pesan) in galat) {
      testWidgets('Program baru, ${g.kode}: judul yang diketik tetap ada dan bisa dikirim lagi', (tester) async {
        final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableKelolaProgram, g, aksi: Kontrak.aksiKelolaProgramSimpan);
        await pasangAdmin(tester, repo: FakeRepoBimbel()..isiProgramAdmin([]), fungsi: fungsi);
        await ketuk(tester, find.widgetWithText(FilledButton, 'Program baru'));
        await isi(tester, find.widgetWithText(TextField, 'Judul'), 'Bimbel Ayo Kuliah 2027');
        await ketuk(tester, find.widgetWithText(FilledButton, 'Buat'));
        expect(find.text(pesan), findsOneWidget);
        expect(find.textContaining('coba lagi'), findsNothing);
        expect(tester.widget<TextField>(find.widgetWithText(TextField, 'Judul')).controller!.text, 'Bimbel Ayo Kuliah 2027');
        expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Buat')).onPressed, isNotNull);
      });

      testWidgets('Salin program, ${g.kode}: judul yang diketik tetap ada dan bisa dikirim lagi', (tester) async {
        final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableKelolaProgram, g, aksi: Kontrak.aksiKelolaProgramSalin);
        await pasangAdmin(tester, repo: FakeRepoBimbel()..isiProgramAdmin([programContoh()]), fungsi: fungsi);
        await ketuk(tester, find.byTooltip('Menu program Bimbel UTBK Angkatan Contoh'));
        await ketuk(tester, find.text('Salin'));
        await isi(tester, find.widgetWithText(TextField, 'Judul program baru'), 'Bimbel Ayo Kuliah 2028');
        await ketuk(tester, find.widgetWithText(FilledButton, 'Salin'));
        expect(find.text(pesan), findsOneWidget);
        expect(find.textContaining('coba lagi'), findsNothing);
        expect(tester.widget<TextField>(find.widgetWithText(TextField, 'Judul program baru')).controller!.text, 'Bimbel Ayo Kuliah 2028');
        expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Salin')).onPressed, isNotNull);
      });
    }
  });

  testWidgets('dialog Program baru: ketukan di luar menutupnya, tetapi tidak selagi membuat; sesudah selesai programnya dibuka (A-210)', (tester) async {
    final fungsi = fungsiEditor();
    final tahan = fungsi.tahan(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramSimpan);
    final repo = FakeRepoBimbel()
      ..isiProgramAdmin([])
      ..isiProgram('prog-baru-1', programDraf());
    final router = await pasangAdmin(tester, repo: repo, fungsi: fungsi);
    final judul = find.widgetWithText(TextField, 'Judul');
    await ketuk(tester, find.widgetWithText(FilledButton, 'Program baru'));
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(judul, findsNothing);

    await ketuk(tester, find.widgetWithText(FilledButton, 'Program baru'));
    await isi(tester, judul, 'Bimbel Ayo Kuliah 2027');
    await tester.tap(find.widgetWithText(FilledButton, 'Buat'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'Membuat'), findsOneWidget);
    tahan.complete({'programId': 'prog-baru-1'});
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/admin/program/prog-baru-1');
  });

  // Kembali di browser atau ponsel mengganti halaman dan menutup dialognya, padahal server tetap membuat programnya.
  group('Kembali di browser selagi mengirim: hasilnya tetap dikabarkan, supaya programnya tidak dibuat dua kali (A-210)', () {
    const judul = 'Bimbel Ayo Kuliah 2028';
    const sudahDibuat = 'Program "$judul" sudah dibuat sebagai draf. Buka dari daftar program.';
    final galat = [
      (const GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.'), 'Program "$judul" gagal dibuat. Kamu tidak punya izin untuk melakukan ini.'),
      (
        const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau),
        'Server tidak menjawab. Program "$judul" mungkin sudah dibuat. Periksa daftar program sebelum membuatnya lagi.',
      ),
    ];

    for (final salin in [false, true]) {
      final nama = salin ? 'Salin program' : 'Program baru';
      final aksi = salin ? Kontrak.aksiKelolaProgramSalin : Kontrak.aksiKelolaProgramSimpan;

      /// Kirim dialognya dari daftar program, lalu Kembali ke halaman sebelumnya. [selesaikanAnimasi] false: dialognya
      /// masih menutup saat fungsi ini selesai.
      Future<void> kirimLaluKembali(WidgetTester tester, FakeFungsiBimbel fungsi, {bool selesaikanAnimasi = true}) async {
        final riwayat = RiwayatPeramban(tester);
        final router = await pasangAdmin(tester, repo: FakeRepoBimbel()..isiProgramAdmin([programContoh()]), fungsi: fungsi, lokasi: '/program/lain');
        router.go('/admin/program');
        await tester.pumpAndSettle();
        if (salin) {
          await ketuk(tester, find.byTooltip('Menu program Bimbel UTBK Angkatan Contoh'));
          await ketuk(tester, find.text('Salin'));
        } else {
          await ketuk(tester, find.widgetWithText(FloatingActionButton, 'Program baru'));
        }
        await isi(tester, find.widgetWithText(TextField, salin ? 'Judul program baru' : 'Judul'), judul);
        await tester.tap(find.widgetWithText(FilledButton, salin ? 'Salin' : 'Buat'));
        await tester.pumpAndSettle();
        expect(find.widgetWithText(FilledButton, salin ? 'Menyalin' : 'Membuat'), findsOneWidget);
        await riwayat.kembali(router);
        if (selesaikanAnimasi) {
          await tester.pumpAndSettle();
          expect(find.byType(AlertDialog), findsNothing);
        } else {
          await tester.pump();
          expect(find.byType(AlertDialog), findsOneWidget);
        }
      }

      testWidgets('$nama: programnya jadi', (tester) async {
        final fungsi = FakeFungsiBimbel();
        final tahan = fungsi.tahan(Kontrak.callableKelolaProgram, aksi: aksi);
        await kirimLaluKembali(tester, fungsi);
        expect(find.byType(SnackBar), findsNothing);
        tahan.complete({'programId': 'prog-baru-1'});
        await tester.pumpAndSettle();
        expect(find.text(sudahDibuat), findsOneWidget);
        expect(find.text('Halaman siswa'), findsOneWidget, reason: 'admin sudah pergi: halamannya tidak dipindah');
      });

      testWidgets('$nama: jawabannya datang selagi dialognya masih menutup', (tester) async {
        final fungsi = FakeFungsiBimbel();
        final tahan = fungsi.tahan(Kontrak.callableKelolaProgram, aksi: aksi);
        await kirimLaluKembali(tester, fungsi, selesaikanAnimasi: false);
        tahan.complete({'programId': 'prog-baru-1'});
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text(sudahDibuat), findsOneWidget);
        expect(find.text('Halaman siswa'), findsOneWidget);
      });

      for (final (g, pesan) in galat) {
        testWidgets('$nama: ${g.kode}', (tester) async {
          final fungsi = FakeFungsiBimbel();
          final tahan = fungsi.tahan(Kontrak.callableKelolaProgram, aksi: aksi);
          await kirimLaluKembali(tester, fungsi);
          tahan.completeError(g);
          await tester.pumpAndSettle();
          expect(find.text(pesan), findsOneWidget);
          expect(find.text('Halaman siswa'), findsOneWidget);
        });
      }
    }

    testWidgets('Salin program dari langkah Lanjutan, lalu Kembali ke langkah sebelumnya', (tester) async {
      final riwayat = RiwayatPeramban(tester);
      final fungsi = fungsiEditor();
      final tahan = fungsi.tahan(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramSalin);
      final repo = FakeRepoBimbel()
        ..isiProgram(idProgramContoh, programContoh())
        ..isiProgram('salinan-1', programDraf());
      const alamat = '/admin/program/$idProgramContoh';
      final router = await pasangAdmin(tester, repo: repo, fungsi: fungsi, lokasi: '$alamat?tab=info');
      router.go('$alamat?tab=lanjutan');
      await tester.pumpAndSettle();
      await ketuk(tester, find.widgetWithText(OutlinedButton, 'Salin program'));
      await tester.tap(find.widgetWithText(FilledButton, 'Salin'));
      await tester.pumpAndSettle();
      await riwayat.kembali(router);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      tahan.complete({'programId': 'salinan-1'});
      await tester.pumpAndSettle();
      expect(find.text('Program "Bimbel UTBK Angkatan Contoh (salinan)" sudah dibuat sebagai draf. Buka dari daftar program.'), findsOneWidget);
      expect(router.state.uri.toString(), '$alamat?tab=info');
    });
  });

  testWidgets('Salin program: kartunya hilang dari daftar selagi menyalin, salinannya tetap dibuka (A-210)', (tester) async {
    final fungsi = fungsiEditor();
    final tahan = fungsi.tahan(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramSalin);
    final repo = FakeRepoBimbel()
      ..isiProgramAdmin([programContoh()])
      ..isiProgram('salinan-1', programDraf());
    final router = await pasangAdmin(tester, repo: repo, fungsi: fungsi);
    await ketuk(tester, find.byTooltip('Menu program Bimbel UTBK Angkatan Contoh'));
    await ketuk(tester, find.text('Salin'));
    await tester.tap(find.widgetWithText(FilledButton, 'Salin'));
    await tester.pumpAndSettle();
    repo.isiProgramAdmin([]);
    await tester.pumpAndSettle();
    expect(find.text('Belum ada program'), findsOneWidget);
    tahan.complete({'programId': 'salinan-1'});
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/admin/program/salinan-1');
    expect(find.text('Program disalin sebagai draf.'), findsOneWidget);
  });

  testWidgets('menu Salin: dialog menawarkan tanggal bergeser dan memanggil salin', (tester) async {
    final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaProgram, {'programId': 'salinan-1'}, aksi: Kontrak.aksiKelolaProgramSalin);
    final repo = FakeRepoBimbel()
      ..isiProgramAdmin([programContoh()])
      ..isiProgram('salinan-1', programDraf());
    final router = await pasangAdmin(tester, repo: repo, fungsi: fungsi);
    await ketuk(tester, find.byTooltip('Menu program Bimbel UTBK Angkatan Contoh'));
    await ketuk(tester, find.text('Salin'));
    expect(find.text('Salin program'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Judul program baru'), findsOneWidget);
    await ketuk(tester, find.widgetWithText(FilledButton, 'Salin'));
    final p = fungsi.panggilanUntuk(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramSalin).single;
    expect(p.data['sumberId'], idProgramContoh);
    expect(p.data['judul'], 'Bimbel UTBK Angkatan Contoh (salinan)');
    expect(p.data['mulaiFase1Baru'], '2028-02-28');
    expect(router.state.uri.path, '/admin/program/salinan-1');
  });

  group('cari dan saring', () {
    List<ProgramBimbel> tiga() => [
      programUbah(id: 'p-terbit', timpa: {'judul': 'Bimbel Terbit Jakarta', 'status': 'terbit', 'dibuat': ts(DateTime.utc(2027, 3, 1))}),
      programUbah(id: 'p-draf', timpa: {'judul': 'Bimbel Draf Surabaya', 'status': 'draf', 'dibuat': ts(DateTime.utc(2027, 2, 1))}),
      programUbah(
        nama: 'seminar lama dengan kuota besar',
        id: 'p-seminar',
        timpa: {'judul': 'Seminar Kampus', 'status': 'terbit', 'tempat': 'Aula Kota Malang', 'waktuAcara': 'Sabtu pagi', 'dibuat': ts(DateTime.utc(2027, 1, 1))},
      ),
    ];
    Finder chip(String kunci) => find.byKey(ValueKey('saring-program-$kunci'));
    String label(WidgetTester tester, String kunci) => (tester.widget<ChoiceChip>(chip(kunci)).label as Text).data!;

    testWidgets('chip status dan jenis berhitungan; Sedang dihapus hanya bila ada', (tester) async {
      await pasangAdmin(tester, repo: FakeRepoBimbel()..isiProgramAdmin(tiga()), lebar: 1280, tinggi: 800);
      expect(label(tester, 'semua'), 'Semua (3)');
      expect(label(tester, 'draf'), 'Draf (1)');
      expect(label(tester, 'terbit'), 'Terbit (2)');
      expect(label(tester, 'selesai'), 'Selesai (0)');
      expect(chip('dihapus'), findsNothing);
      expect(label(tester, 'jenis-semua'), 'Semua jenis (3)');
      expect(label(tester, 'bimbel'), 'Bimbel (2)');
      expect(label(tester, 'seminar'), 'Seminar (1)');
      expect(find.text('Menampilkan 3 dari 3 program.'), findsOneWidget);

      // Hitungan berfaset: memilih Terbit mengubah hitungan jenis, memilih Bimbel mengubah hitungan status.
      await ketuk(tester, chip('terbit'));
      expect(label(tester, 'bimbel'), 'Bimbel (1)');
      expect(label(tester, 'seminar'), 'Seminar (1)');
      expect(label(tester, 'draf'), 'Draf (1)', reason: 'hitungan status tidak tersaring oleh status sendiri');
      expect(find.text('Bimbel Draf Surabaya'), findsNothing);
      await ketuk(tester, chip('bimbel'));
      expect(label(tester, 'terbit'), 'Terbit (1)');
      expect(label(tester, 'draf'), 'Draf (1)');
      expect(find.text('Bimbel Terbit Jakarta'), findsOneWidget);
      expect(find.text('Seminar Kampus'), findsNothing);
      expect(find.text('Menampilkan 1 dari 3 program.'), findsOneWidget);

      final dihapus = programUbah(id: 'p-hapus', timpa: {'judul': 'Program Lama', 'status': 'dihapus'});
      await pasangAdmin(tester, repo: FakeRepoBimbel()..isiProgramAdmin([...tiga(), dihapus]), lebar: 1280, tinggi: 800);
      expect(label(tester, 'dihapus'), 'Sedang dihapus (1)');
    });

    testWidgets('cari judul, tempat, dan waktu acara; tidak cocok lalu Tampilkan semua', (tester) async {
      await pasangAdmin(tester, repo: FakeRepoBimbel()..isiProgramAdmin(tiga()), lebar: 1280, tinggi: 800);
      await isi(tester, find.byKey(const ValueKey('cari-program')), 'malang');
      expect(find.text('Seminar Kampus'), findsOneWidget);
      expect(find.text('Bimbel Terbit Jakarta'), findsNothing);
      expect(label(tester, 'semua'), 'Semua (1)');
      expect(find.text('Menampilkan 1 dari 3 program.'), findsOneWidget);
      await isi(tester, find.byKey(const ValueKey('cari-program')), 'sabtu');
      expect(find.text('Seminar Kampus'), findsOneWidget);
      await isi(tester, find.byKey(const ValueKey('cari-program')), 'bimbel surabaya');
      expect(find.text('Bimbel Draf Surabaya'), findsOneWidget);
      expect(find.text('Seminar Kampus'), findsNothing);

      // Cari "surabaya" lalu pilih Terbit: tidak ada yang cocok.
      await ketuk(tester, chip('terbit'));
      expect(find.text('Tidak ada yang cocok'), findsOneWidget);
      expect(find.text('Belum ada program'), findsNothing);
      await ketuk(tester, find.text('Tampilkan semua'));
      expect(find.text('Tidak ada yang cocok'), findsNothing);
      expect(find.text('Menampilkan 3 dari 3 program.'), findsOneWidget);
      expect(tester.widget<ChoiceChip>(chip('semua')).selected, isTrue);
      expect(tester.widget<TextField>(find.descendant(of: find.byKey(const ValueKey('cari-program')), matching: find.byType(TextField))).controller!.text, isEmpty);
    });

    testWidgets('daftar mencapai batas kueri: catatan bahwa sisanya tidak dimuat', (tester) async {
      final banyak = [
        for (var i = 0; i < Kontrak.kueriProgramAdmin.limit; i++) programUbah(id: 'p$i', timpa: {'judul': 'Program $i'}),
      ];
      await pasangAdmin(tester, repo: FakeRepoBimbel()..isiProgramAdmin(banyak), lebar: 1280, tinggi: 800);
      expect(find.byKey(const ValueKey('program-penuh')), findsOneWidget);
      expect(find.textContaining('Daftar sudah mencapai 200 program'), findsOneWidget);

      await pasangAdmin(tester, repo: FakeRepoBimbel()..isiProgramAdmin(tiga()), lebar: 1280, tinggi: 800);
      expect(find.byKey(const ValueKey('program-penuh')), findsNothing);
    });
  });

  for (final (lebar, tinggi) in ukuranLayar) {
    for (final skala in skalaTeks) {
      testWidgets('tanpa overflow pada $lebar x $tinggi, skala teks $skala', (tester) async {
        final repo = FakeRepoBimbel()..isiProgramAdmin([programContoh(), programSeminar(), programDraf()]);
        await pasangAdmin(tester, repo: repo, lebar: lebar, tinggi: tinggi, skala: skala);
        // Telusuri daftar bertahap: kartu program pertama sampai terakhir.
        final h = await telusuriSemua(tester);
        expect(h.teks, containsAll([
          'Program',
          'Bimbel UTBK Angkatan Contoh',
          '2 kelas · 7 mapel · 3 fase',
          'Seminar Contoh',
          '3 pendaftar',
          'Draf',
          'Program baru',
        ]));
        await gulirKeAwal(tester);
        await ketuk(tester, find.widgetWithText(FloatingActionButton, 'Program baru'));
        expect(find.text('Program uji coba (bisa dihapus bersih)'), findsOneWidget);
        expect(tester.takeException(), isNull);
        // Isi dialog ditelusuri sampai centang Konsultasi Jurusan dan tombolnya.
        final d = await telusuriSemua(tester, gulir: find.byType(Dialog));
        expect(d.teks, containsAll(['Program uji coba (bisa dihapus bersih)', 'Aktifkan Konsultasi Jurusan', 'Buat']));
      });
    }
  }
}
