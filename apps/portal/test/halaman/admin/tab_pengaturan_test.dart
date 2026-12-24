import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException, Timestamp;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/model.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/halaman/admin/tab_pengaturan.dart';

import '../../bimbel/bantu/bantu_telusur.dart';
import '../../bimbel/bantu/fixture_bimbel.dart' show jamTetap;
import '../../bimbel/rute/bantu_rute.dart';
import 'bantu_tryout.dart';
import 'olahan_contoh.dart';

// Pengaturan tryout di ponsel: pilihan "Siapa yang boleh mengerjakan" memuat judul program yang panjang. Tanpa isExpanded,
// tombol dropdown selebar teks terpanjang dan meluap ke luar layar 390 px (temuan audit Safari iOS 2026-12-05).

final _ujian = Ujian(id: 'u1', judul: 'Tryout Contoh', terbit: false, buka: DateTime.utc(2027, 5, 1), tutup: DateTime.utc(2027, 5, 2), programId: 'p1');

final _program = [
  Program(
    id: 'p1',
    jenis: JenisProgram.bimbel,
    judul: 'Bimbel Intensif Ayo Kuliah Persiapan UTBK SNBT 2027 Gelombang Pertama',
    terbit: true,
    buka: DateTime.utc(2027, 1, 1),
    tutup: DateTime.utc(2027, 2, 1),
  ),
];

final _simpan = find.byKey(const ValueKey('simpan-pengaturan'));
final _petunjuk = find.widgetWithText(TextField, 'Petunjuk tambahan (opsional)');

/// Tab Pengaturan di layar tinggi, jadi semua isiannya terlihat tanpa menggulir. [ujian] yang diganti sesudahnya sampai ke tab
/// seperti tryout yang berubah di server.
Future<RepoTryoutPalsu> _pasang(WidgetTester tester, ValueNotifier<Ujian> ujian, {DateTime? sekarang}) async {
  final repo = RepoTryoutPalsu(const []);
  addTearDown(repo.tutup);
  aturLayar(tester, 1280, 3000);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      retry: (_, _) => null,
      overrides: [
        repoProvider.overrideWithValue(repo),
        semuaProgramProvider.overrideWith((ref) => Stream.value(_program)),
        jamTetap(sekarang ?? DateTime.utc(2027, 5, 3)),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: ValueListenableBuilder(valueListenable: ujian, builder: (context, u, _) => TabPengaturan(ujian: u)),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

/// [_ujian] dengan isian lain, seperti disimpan admin di tempat lain.
Ujian _ujianLain({
  String judul = 'Tryout Contoh',
  String deskripsi = '',
  DateTime? tutup,
  String? programId = 'p1',
  PengaturanUjian pengaturan = const PengaturanUjian(),
  bool terbit = false,
  DateTime? skorDihitung,
}) => Ujian(
  id: 'u1',
  judul: judul,
  deskripsi: deskripsi,
  terbit: terbit,
  buka: DateTime.utc(2027, 5, 1),
  tutup: tutup ?? DateTime.utc(2027, 5, 2),
  programId: programId,
  pengaturan: pengaturan,
  skorDihitung: skorDihitung,
);

/// Ganti tanggal di baris [baris] ("Dibuka" atau "Ditutup") ke [tanggal] bulan yang sama, dengan jam yang tetap.
Future<void> _pilihTanggal(WidgetTester tester, String baris, int tanggal) async {
  await tester.tap(find.widgetWithText(ListTile, baris));
  await tester.pumpAndSettle();
  await tester.tap(find.descendant(of: find.byType(DatePickerDialog), matching: find.text('$tanggal')));
  await tester.pumpAndSettle();
  for (final dialog in [DatePickerDialog, TimePickerDialog]) {
    await tester.tap(find.descendant(of: find.byType(dialog), matching: find.text('OK')));
    await tester.pumpAndSettle();
  }
}

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('dua admin membuka tryout yang sama', () {
    testWidgets('waktu tutup dan peserta dari admin lain tampil, dan Simpan hanya menulis yang disunting di sini', (tester) async {
      final ujian = ValueNotifier(_ujianLain());
      final repo = await _pasang(tester, ujian);
      expect(find.text('Minggu, 2 Mei 2027, 07.00 WIB'), findsOneWidget);
      await tester.enterText(_petunjuk, 'Siapkan kertas.');
      ujian.value = _ujianLain(judul: 'Tryout Akbar', tutup: DateTime.utc(2027, 5, 2, 3), programId: null);
      await tester.pumpAndSettle();
      expect(find.text('Minggu, 2 Mei 2027, 10.00 WIB'), findsOneWidget);
      expect(tester.widget<TextField>(find.widgetWithText(TextField, 'Judul')).controller!.text, 'Tryout Akbar');
      expect(find.text('Semua siswa yang punya akun'), findsOneWidget);
      expect(find.text('Hanya peserta diterima: ${_program.first.judul}'), findsNothing);

      await tester.tap(_simpan);
      await tester.pumpAndSettle();
      expect(repo.pembaruan, [
        {'deskripsi': 'Siapkan kertas.'},
      ]);
      expect(find.text('Semua perubahan tersimpan.'), findsOneWidget);
    });

    testWidgets('metode skor dari admin lain tidak ditimpa simpanan pengaturan lain', (tester) async {
      final ujian = ValueNotifier(_ujianLain());
      final repo = await _pasang(tester, ujian);
      await tester.tap(find.text('Tampilkan jumlah benar segera'));
      await tester.pumpAndSettle();
      ujian.value = _ujianLain(pengaturan: const PengaturanUjian(metodeSkor: MetodeSkor.irt, acakSoal: true));
      await tester.pumpAndSettle();
      expect(tester.widget<RadioGroup<MetodeSkor>>(find.byType(RadioGroup<MetodeSkor>)).groupValue, MetodeSkor.irt);
      expect(tester.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, 'Acak urutan soal')).value, isTrue);
      expect(tester.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, 'Tampilkan jumlah benar segera')).value, isTrue);

      await tester.tap(_simpan);
      await tester.pumpAndSettle();
      expect(repo.pembaruan, [
        {'pengaturan.tampilkanHasil': 'segera'},
      ]);
    });

    testWidgets('kolom yang sedang disunting tidak berubah di bawah tangan', (tester) async {
      final ujian = ValueNotifier(_ujianLain(deskripsi: 'Lama'));
      final repo = await _pasang(tester, ujian);
      await tester.enterText(_petunjuk, 'Tulisanku');
      await tester.tap(find.text('Wajib layar penuh'));
      await tester.pumpAndSettle();
      ujian.value = _ujianLain(deskripsi: 'Tulisan admin lain', pengaturan: const PengaturanUjian(pengawasan: false));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(_petunjuk).controller!.text, 'Tulisanku');
      expect(tester.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, 'Wajib layar penuh')).value, isTrue);

      await tester.tap(_simpan);
      await tester.pumpAndSettle();
      expect(repo.pembaruan, [
        {
          'deskripsi': 'Tulisanku',
          'pengaturan.pengawasan': {'aktif': true, 'batasPelanggaran': 0, 'layarPenuh': true},
        },
      ]);
    });

    testWidgets('simpanan yang ditolak server: isian tetap ada walau tryoutnya sempat tampil tersimpan', (tester) async {
      final ujian = ValueNotifier(_ujianLain());
      final repo = await _pasang(tester, ujian);
      final jawaban = Completer<void>();
      repo.jawabanPerbarui = jawaban.future;
      await tester.enterText(_petunjuk, 'Siapkan kertas.');
      await tester.pump();
      await tester.tap(_simpan);
      await tester.pump();
      // Aliran Firestore memancarkan tulisan lokal lebih dulu, lalu kembali ke isi server saat ditolak.
      ujian.value = _ujianLain(deskripsi: 'Siapkan kertas.');
      await tester.pump();
      ujian.value = _ujianLain();
      await tester.pump();
      jawaban.completeError(FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Gagal menyimpan: '), findsOneWidget);
      expect(tester.widget<TextField>(_petunjuk).controller!.text, 'Siapkan kertas.');
      expect(find.text('Ada perubahan yang belum disimpan.'), findsOneWidget);
    });

    testWidgets('yang diketik selagi menyimpan tetap ditandai belum disimpan', (tester) async {
      final repo = await _pasang(tester, ValueNotifier(_ujianLain()));
      final jawaban = Completer<void>();
      repo.jawabanPerbarui = jawaban.future;
      await tester.enterText(_petunjuk, 'Siapkan');
      await tester.pump();
      await tester.tap(_simpan);
      await tester.pump();
      await tester.enterText(_petunjuk, 'Siapkan kertas.');
      jawaban.complete();
      await tester.pumpAndSettle();
      expect(find.text('Ada perubahan yang belum disimpan.'), findsOneWidget);
      await tester.tap(_simpan);
      await tester.pumpAndSettle();
      expect(repo.pembaruan, [
        {'deskripsi': 'Siapkan'},
        {'deskripsi': 'Siapkan kertas.'},
      ]);
    });

    testWidgets('isian yang dikembalikan ke nilai tersimpan tidak perlu disimpan', (tester) async {
      await _pasang(tester, ValueNotifier(_ujianLain()));
      await tester.tap(find.text('Acak urutan soal'));
      await tester.pumpAndSettle();
      expect(find.text('Ada perubahan yang belum disimpan.'), findsOneWidget);
      await tester.tap(find.text('Acak urutan soal'));
      await tester.pumpAndSettle();
      expect(find.text('Semua perubahan tersimpan.'), findsOneWidget);
      expect(tester.widget<FilledButton>(_simpan).onPressed, isNull);
    });
  });

  testWidgets('jadwal menjelaskan akibat waktu tutup bagi subtes yang sedang berjalan', (tester) async {
    await _pasang(tester, ValueNotifier(_ujianLain()));
    expect(
      find.text(
        'Peserta bisa mulai kapan saja di antara kedua waktu ini. Subtes yang dimulai mendekati waktu tutup akan berakhir saat '
        'tryout ditutup. Memajukan waktu tutup tidak memotong subtes yang sudah berjalan.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('membuka lagi tryout yang sudah berskor: pesan simpan menyebut skornya disembunyikan dan perlu dihitung ulang', (tester) async {
    const pesan = 'Skor yang sudah dihitung disembunyikan selama tryout dibuka lagi. Sesudah ditutup, tekan Hitung ulang skor di tab Hasil.';
    final repo = await _pasang(tester, ValueNotifier(_ujianLain(terbit: true, skorDihitung: DateTime.utc(2027, 5, 2, 1))));
    await tester.enterText(_petunjuk, 'Siapkan kertas.');
    await tester.pumpAndSettle();
    await tester.tap(_simpan);
    await tester.pumpAndSettle();
    expect(find.text('Pengaturan tersimpan.'), findsOneWidget, reason: 'waktu tutupnya tidak diubah');

    await _pilihTanggal(tester, 'Ditutup', 4);
    await tester.tap(_simpan);
    await tester.pumpAndSettle();
    expect(repo.pembaruan.last, {'tutup': Timestamp.fromDate(DateTime.utc(2027, 5, 4))});
    expect(find.text('Pengaturan tersimpan. $pesan'), findsOneWidget);
  });

  testWidgets('waktu tutup tryout yang sedang buka diubah: diperpanjang menyebut batas waktu peserta yang tetap', (tester) async {
    const pesan =
        'Pengaturan tersimpan. Peserta yang sedang mengerjakan tetap memakai batas waktu lamanya. '
        'Tambah waktunya lewat Bantu peserta di tab Hasil.';
    final ujian = ValueNotifier(_ujianLain(terbit: true, tutup: DateTime.utc(2027, 5, 10)));
    await _pasang(tester, ujian);
    await _pilihTanggal(tester, 'Ditutup', 12);
    await tester.tap(_simpan);
    await tester.pumpAndSettle();
    expect(find.text(pesan), findsOneWidget);
    await tutupPesan(tester);

    ujian.value = _ujianLain(terbit: true, tutup: DateTime.utc(2027, 5, 12));
    await tester.pumpAndSettle();
    await _pilihTanggal(tester, 'Ditutup', 8);
    await tester.tap(_simpan);
    await tester.pumpAndSettle();
    expect(find.text('Pengaturan tersimpan.'), findsOneWidget, reason: 'dimajukan, masih di depan: tidak ada yang perlu ditolong');
  });

  group('metode skor', () {
    Future<RepoTryoutPalsu> pasang(WidgetTester tester, Ujian ujian) => _pasang(tester, ValueNotifier(ujian));

    testWidgets('dipilih lalu disimpan; keterangan jumlah benar ikut berubah', (tester) async {
      final repo = await pasang(tester, _ujian);
      expect(find.textContaining('admin menekan Hitung skor.'), findsOneWidget);
      expect(find.textContaining('Perubahan metode berlaku'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('metode-skor-irt')));
      await tester.pumpAndSettle();
      expect(find.textContaining('admin menerbitkan skor.'), findsOneWidget);
      await tester.tap(_simpan);
      await tester.pumpAndSettle();
      expect(repo.pembaruan, [
        {'pengaturan.metodeSkor': 'irt'},
      ]);
    });

    testWidgets('mengubah pengaturan lain tidak mengembalikan metode ke bobot', (tester) async {
      final repo = await pasang(tester, ujianIrt());
      await tester.tap(find.text('Tampilkan jumlah benar segera'));
      await tester.pumpAndSettle();
      await tester.tap(_simpan);
      await tester.pumpAndSettle();
      expect(repo.pembaruan, [
        {'pengaturan.tampilkanHasil': 'setelahTutup'},
      ]);
    });

    testWidgets('skor sudah tampil: perubahan berlaku saat dihitung ulang', (tester) async {
      await pasang(tester, ujianIrt(skorDihitung: DateTime.utc(2027, 5, 2, 4), skorMetode: MetodeSkor.bobot));
      expect(
        find.text(
          'Skor yang sekarang tampil ke peserta memakai Bobot kesulitan (cara lama). Perubahan metode berlaku saat kamu menekan Hitung ulang skor di tab Hasil.',
        ),
        findsOneWidget,
      );
    });
  });

  for (final (lebar, tinggi) in ukuranLayar) {
    for (final skala in skalaTeks) {
      testWidgets('pengaturan tryout dengan judul program panjang tanpa overflow pada $lebar x $tinggi, skala teks $skala', (tester) async {
        aturLayar(tester, lebar, tinggi);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [semuaProgramProvider.overrideWith((ref) => Stream.value(_program))],
            child: MaterialApp(
              builder: skalaBuilder(skala),
              home: Scaffold(body: TabPengaturan(ujian: _ujian)),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final pilihan = find.text('Hanya peserta diterima: ${_program.first.judul}');
        await tester.scrollUntilVisible(pilihan, 200, scrollable: find.byType(Scrollable).first);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(tester.getRect(find.byType(DropdownButtonFormField<String?>)).right, lessThanOrEqualTo(lebar));
      });
    }
  }
}
