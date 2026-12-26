import 'dart:async';
import 'dart:typed_data';

import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/halaman/admin/dialog_stimulus.dart';
import 'package:portal/layanan/batas_tulis.dart' show GalatTertunda;
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/widget/editor_konten.dart';
import 'package:material_ui/material_ui.dart';

import '../../bimbel/banksoal/bantu_bank.dart' show pngKecil;
import 'bantu_tryout.dart';

Future<RepoTryoutPalsu> _buka(WidgetTester tester, {BerkasGambar? berkas}) async {
  final repo = RepoTryoutPalsu(const []);
  addTearDown(repo.tutup);
  tester.view
    ..physicalSize = const Size(390, 844)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [repoProvider.overrideWithValue(repo), pemilihGambarProvider.overrideWithValue(() async => berkas)],
      child: MaterialApp(
        home: Consumer(
          builder: (context, ref, _) => Scaffold(
            body: TextButton(onPressed: () => bukaDialogStimulus(context, ref, ujianId: 'u1', subtesId: 'pk'), child: const Text('Buka')),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Buka'));
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  testWidgets('simpan kosong: galat tampil di dalam dialog, bukan snackbar di belakangnya', (tester) async {
    await _buka(tester);
    expect(find.text('Judul bacaan'), findsOneWidget);
    expect(find.text('Terlihat oleh peserta.'), findsOneWidget);
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('Judul bacaan wajib diisi.'), findsOneWidget);
    expect(find.text('Isi bacaan wajib diisi.'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    await tester.enterText(find.byType(TextField).first, 'Teks 1');
    await tester.pumpAndSettle();
    expect(find.text('Judul bacaan wajib diisi.'), findsNothing);
  });

  testWidgets('gambar dari situs luar ditahan, dengan sebabnya di dalam dialog (A-226)', (tester) async {
    const pesan = 'Ada gambar dari situs luar yang tidak akan tampil. Unggah gambarnya lewat tombol gambar.';
    final repo = await _buka(tester);
    await tester.enterText(find.byType(TextField).first, 'Teks 1');
    await tester.enterText(find.byType(TextField).last, 'Lihat ![grafik](https://i.imgur.com/contoh.png)');
    await tester.pumpAndSettle();
    expect(find.text(pesan), findsNothing, reason: 'baru diperiksa saat disimpan');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(AlertDialog), matching: find.text(pesan)), findsOneWidget);
    expect(repo.stimulusTersimpan, isEmpty);
    await tester.enterText(find.byType(TextField).last, 'Lihat ![grafik](https://kertaskosong.id/gambar/contoh.png)');
    await tester.pumpAndSettle();
    expect(find.text(pesan), findsNothing);
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(repo.stimulusTersimpan.single.judul, 'Teks 1');
  });

  testWidgets('berkas yang bukan gambar: sebabnya tampil di dalam dialog (A-227)', (tester) async {
    final repo = await _buka(tester, berkas: (nama: 'soal.pdf', ekstensi: 'pdf', data: Uint8List.fromList('%PDF-1.7'.codeUnits)));
    await tester.tap(find.text('Gambar'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(AlertDialog), matching: find.text('Gambar harus berformat JPEG, PNG, atau WebP.')), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    expect(repo.unggahan, isEmpty);
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing, reason: 'belum ada yang ditulis, jadi tidak ditanyakan');
  });

  testWidgets('gambar yang masih dikirim: Simpan menunggu, Batal bertanya, dan jawaban terlambat tidak menimbulkan galat (A-227)', (tester) async {
    const tunggu = 'Tunggu gambar selesai diunggah.';
    bool simpanAktif() => tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Simpan')).enabled;
    final repo = await _buka(tester, berkas: (nama: 'grafik.png', ekstensi: 'png', data: pngKecil()));
    await tester.enterText(find.byType(TextField).first, 'Teks 1');
    repo.tahanUnggah = Completer<void>();
    await tester.tap(find.text('Gambar'));
    await tester.pump();
    await tester.pump();
    expect(simpanAktif(), isFalse);
    expect(find.descendant(of: find.byType(AlertDialog), matching: find.text(tunggu)), findsOneWidget);
    repo.tahanUnggah!.complete();
    await tester.pumpAndSettle();
    expect(find.text(tunggu), findsNothing);
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(repo.stimulusTersimpan.single.teks, '![gambar](https://kertaskosong.id/soal/u1/gambar-1.png)');

    await tester.tap(find.text('Buka'));
    await tester.pumpAndSettle();
    repo.tahanUnggah = Completer<void>();
    await tester.tap(find.text('Gambar'));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('Batal'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Buang perubahan?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Buang'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    repo.tahanUnggah!.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('simpanan yang ditolak: sebabnya di dalam dialog, dan hilang saat disimpan lagi (A-227)', (tester) async {
    const pesan = 'Gagal menyimpan bacaan: Kamu tidak punya izin untuk melakukan ini.';
    final repo = await _buka(tester);
    repo.galatStimulus = const GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.');
    await tester.enterText(find.byType(TextField).first, 'Teks 1');
    await tester.enterText(find.byType(TextField).last, 'Isi bacaan yang panjang.\n' * 40);
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(AlertDialog), matching: find.text(pesan)).hitTestable(), findsOneWidget, reason: 'terlihat tanpa menggulir');
    expect(find.semantics.byPredicate((n) => n.label.contains(pesan) && n.flagsCollection.isLiveRegion), findsOne);
    expect(find.byType(SnackBar), findsNothing);
    repo.galatStimulus = null;
    await tester.tap(find.text('Simpan'));
    await tester.pump();
    expect(find.text(pesan), findsNothing);
    await tester.pumpAndSettle();
    expect(repo.stimulusTersimpan, hasLength(1));
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('koneksi terputus: dialog terkunci sampai server menjawab, boleh ditutup, dan bacaan tidak tersimpan dua kali (A-227)', (tester) async {
    const pesan = 'Koneksi terputus. Bacaan ini terkirim sendiri begitu tersambung lagi. Jangan tutup tab ini.';
    bool simpanAktif() => tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Simpan')).enabled;
    for (final akhir in ['tersimpan', 'ditolak', 'ditutup']) {
      await tester.pumpWidget(const SizedBox());
      final repo = await _buka(tester);
      final server = Completer<String>();
      repo.galatStimulus = GalatTertunda(server.future);
      await tester.enterText(find.byType(TextField).first, 'Teks 1');
      await tester.enterText(find.byType(TextField).last, 'Isi bacaan.\n' * 40);
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 10));
      expect(find.descendant(of: find.byType(AlertDialog), matching: find.text(pesan)).hitTestable(), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      expect(simpanAktif(), isFalse);
      expect(find.byType(TextField).hitTestable(), findsNothing, reason: 'isian terkunci');
      switch (akhir) {
        case 'tersimpan':
          server.complete('bacaan-1');
          await tester.pumpAndSettle();
          expect(find.byType(AlertDialog), findsNothing);
        case 'ditolak':
          server.completeError(FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'));
          await tester.pumpAndSettle();
          expect(find.text(pesan), findsNothing);
          expect(find.text('Gagal menyimpan bacaan: Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
          expect(simpanAktif(), isTrue);
          await tester.tap(find.text('Batal'));
          await tester.pumpAndSettle();
          expect(find.text('Buang perubahan?'), findsOneWidget);
        case 'ditutup':
          await tester.tap(find.text('Tutup'));
          await tester.pumpAndSettle();
          expect(find.text('Buang perubahan?'), findsNothing);
          expect(find.byType(AlertDialog), findsNothing);
          server.complete('bacaan-1');
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
      }
      expect(repo.percobaanStimulus, 1);
    }
  });

  testWidgets('batal: bertanya hanya bila ada ketikan', (tester) async {
    await _buka(tester);
    await tester.enterText(find.byType(TextField).first, 'Teks 1');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(find.text('Buang perubahan?'), findsOneWidget);
    await tester.tap(find.text('Batal').last);
    await tester.pumpAndSettle();
    expect(find.text('Teks 1'), findsOneWidget, reason: 'ketikan masih ada');
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Buang'));
    await tester.pumpAndSettle();
    expect(find.text('Tambah bacaan'), findsNothing);

    await tester.tap(find.text('Buka'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(find.text('Buang perubahan?'), findsNothing);
    expect(find.text('Tambah bacaan'), findsNothing);
  });
}
