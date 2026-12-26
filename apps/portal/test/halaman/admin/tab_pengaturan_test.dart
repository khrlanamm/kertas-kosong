import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException, Timestamp;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/model.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/halaman/admin/tab_pengaturan.dart';
import 'package:portal/layanan/batas_tulis.dart';
import 'package:portal/util/bimbel/suntingan_belum_disimpan.dart';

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
/// seperti tryout yang berubah di server. [sesi] null: belum terbaca.
Future<RepoTryoutPalsu> _pasang(WidgetTester tester, ValueNotifier<Ujian> ujian, {DateTime? sekarang, List<Sesi>? sesi = const [], List<Program>? program}) async {
  final repo = RepoTryoutPalsu(const [])..sesi = sesi;
  addTearDown(repo.tutup);
  aturLayar(tester, 1280, 3000);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      retry: (_, _) => null,
      overrides: [
        repoProvider.overrideWithValue(repo),
        semuaProgramProvider.overrideWith((ref) => Stream.value(program ?? _program)),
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
  DateTime? buka,
  DateTime? tutup,
  String? programId = 'p1',
  PengaturanUjian pengaturan = const PengaturanUjian(),
  bool terbit = false,
  DateTime? skorDihitung,
  List<int> durasiMenit = const [],
}) => Ujian(
  id: 'u1',
  judul: judul,
  deskripsi: deskripsi,
  terbit: terbit,
  buka: buka ?? DateTime.utc(2027, 5, 1),
  tutup: tutup ?? DateTime.utc(2027, 5, 2),
  programId: programId,
  pengaturan: pengaturan,
  skorDihitung: skorDihitung,
  subtes: [for (final (i, menit) in durasiMenit.indexed) Subtes(id: 's$i', nama: 'Subtes ${i + 1}', durasiDetik: menit * 60)],
  jumlahSoal: {for (final i in durasiMenit.indexed) 's${i.$1}': 20},
);

/// Ada suntingan yang ditanyakan dulu sebelum halaman ditinggalkan.
bool _adaTanda(WidgetTester tester) => ProviderScope.containerOf(tester.element(find.byType(TabPengaturan))).read(suntinganBelumDisimpanProvider).ada;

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

  group('koneksi putus saat menyimpan', () {
    const menunggu = 'Menunggu koneksi. Perubahan terkirim sendiri.';

    /// Majukan waktu tutup, tekan Simpan, lalu tunggu sampai lewat [batasTulis]. Server menjawab lewat completer-nya.
    Future<(RepoTryoutPalsu, Completer<void>)> simpanTertunda(WidgetTester tester, ValueNotifier<Ujian> ujian) async {
      final repo = await _pasang(tester, ujian);
      await _pilihTanggal(tester, 'Ditutup', 8);
      final server = Completer<void>();
      repo.jawabanPerbarui = batasiTulis(server.future);
      await tester.tap(_simpan);
      await tester.pump(batasTulis);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(galatTulisTertunda.pesan), findsOneWidget);
      expect(find.text(menunggu), findsOneWidget);
      expect(tester.widget<FilledButton>(_simpan).onPressed, isNull, reason: 'sudah diantre; jangan dikirim dua kali');
      expect(_adaTanda(tester), isFalse, reason: 'keluar halaman tidak membuang apa pun');
      return (repo, server);
    }

    testWidgets('terkirim sesudah tersambung: isiannya dilepas dan kembali mengikuti server', (tester) async {
      final ujian = ValueNotifier(_ujianLain());
      final (repo, server) = await simpanTertunda(tester, ujian);
      ujian.value = _ujianLain(tutup: DateTime.utc(2027, 5, 8));
      server.complete();
      await tester.pumpAndSettle();
      expect(find.text('Pengaturan tersimpan.'), findsOneWidget);
      expect(find.text('Semua perubahan tersimpan.'), findsOneWidget);
      expect(_adaTanda(tester), isFalse);

      // Admin lain memperpanjang waktu tutupnya: tampil di sini, dan simpanan berikutnya tidak mengembalikannya.
      ujian.value = _ujianLain(tutup: DateTime.utc(2027, 5, 9));
      await tester.pumpAndSettle();
      expect(find.text('Minggu, 9 Mei 2027, 07.00 WIB'), findsOneWidget);
      repo.jawabanPerbarui = null;
      await tester.enterText(_petunjuk, 'Siapkan kertas.');
      await tester.pumpAndSettle();
      await tester.tap(_simpan);
      await tester.pumpAndSettle();
      expect(repo.pembaruan, [
        {'tutup': Timestamp.fromDate(DateTime.utc(2027, 5, 8))},
        {'deskripsi': 'Siapkan kertas.'},
      ]);
    });

    testWidgets('ditolak sesudah tersambung: isian tetap ada, ditandai lagi, dan bisa disimpan ulang', (tester) async {
      final (repo, server) = await simpanTertunda(tester, ValueNotifier(_ujianLain()));
      server.completeError(FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'));
      await tester.pumpAndSettle();
      expect(find.text('Gagal menyimpan: Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
      expect(find.text('Sabtu, 8 Mei 2027, 07.00 WIB'), findsOneWidget);
      expect(find.text('Ada perubahan yang belum disimpan.'), findsOneWidget);
      expect(_adaTanda(tester), isTrue);
      repo.jawabanPerbarui = null;
      await tester.tap(_simpan);
      await tester.pumpAndSettle();
      expect(repo.pembaruan, hasLength(2));
      expect(find.text('Semua perubahan tersimpan.'), findsOneWidget);
    });

    const sebagian = 'Menunggu koneksi. Yang kamu ubah sesudah menekan Simpan belum tersimpan.';

    testWidgets('yang disunting selagi menunggu ditandai belum disimpan', (tester) async {
      final (_, server) = await simpanTertunda(tester, ValueNotifier(_ujianLain()));
      await tester.enterText(_petunjuk, 'Siapkan kertas.');
      await tester.pump();
      expect(_adaTanda(tester), isTrue);
      expect(find.text(sebagian), findsOneWidget);
      expect(find.text(menunggu), findsNothing);
      server.complete();
      await tester.pumpAndSettle();
      expect(find.text('Ada perubahan yang belum disimpan.'), findsOneWidget);
      expect(_adaTanda(tester), isTrue);
    });

    // Isian tetap bisa disunting sebelum batas waktunya lewat, dan yang disunting sesudah Simpan ditekan tidak ikut diantre.
    testWidgets('yang disunting di antara Simpan dan batas waktunya tetap ditandai belum disimpan', (tester) async {
      final repo = await _pasang(tester, ValueNotifier(_ujianLain()));
      await tester.enterText(_petunjuk, 'Siapkan');
      await tester.pump();
      final server = Completer<void>();
      repo.jawabanPerbarui = batasiTulis(server.future);
      await tester.tap(_simpan);
      await tester.pump(const Duration(seconds: 3));
      await tester.enterText(_petunjuk, 'Siapkan kertas.');
      await tester.pump(batasTulis);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(galatTulisTertunda.pesan), findsOneWidget);
      expect(_adaTanda(tester), isTrue, reason: 'keluar halaman masih membuang ketikan sesudah Simpan');
      expect(find.text(sebagian), findsOneWidget);
      expect(find.text(menunggu), findsNothing);

      // Dikembalikan ke yang sudah diantre: tidak ada lagi yang hilang bila halamannya ditinggalkan.
      await tester.enterText(_petunjuk, 'Siapkan');
      await tester.pump();
      expect(_adaTanda(tester), isFalse);
      expect(find.text(menunggu), findsOneWidget);

      await tester.enterText(_petunjuk, 'Siapkan kertas dan pensil.');
      server.complete();
      await tester.pumpAndSettle();
      expect(find.text('Ada perubahan yang belum disimpan.'), findsOneWidget);
      expect(_adaTanda(tester), isTrue);
      repo.jawabanPerbarui = null;
      await tester.tap(_simpan);
      await tester.pumpAndSettle();
      expect(repo.pembaruan, [
        {'deskripsi': 'Siapkan'},
        {'deskripsi': 'Siapkan kertas dan pensil.'},
      ]);
      expect(_adaTanda(tester), isFalse);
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

  group('Terbitkan memeriksa jadwal', () {
    Future<void> tekanTerbitkan(WidgetTester tester) async {
      await tester.tap(find.widgetWithText(FilledButton, 'Terbitkan'));
      await tester.pumpAndSettle();
    }

    testWidgets('waktu tutup yang sudah lewat ditolak', (tester) async {
      final repo = await _pasang(tester, ValueNotifier(_ujianLain(durasiMenit: [30])));
      await tekanTerbitkan(tester);
      expect(find.text('Belum bisa diterbitkan'), findsOneWidget);
      expect(find.text('• Waktu tutup sudah lewat. Ubah jadwalnya, lalu simpan.'), findsOneWidget);
      await tester.tap(find.text('Mengerti'));
      await tester.pumpAndSettle();
      expect(repo.pembaruan, isEmpty);
    });

    testWidgets('waktu tutup sudah lewat, tetapi sudah ada yang mengerjakan: bisa diterbitkan lagi dengan konfirmasi sendiri', (tester) async {
      final repo = await _pasang(tester, ValueNotifier(_ujianLain(durasiMenit: [30], skorDihitung: DateTime.utc(2027, 5, 2, 1))));
      repo.pesertaAda = true;
      await tekanTerbitkan(tester);
      expect(find.text('Belum bisa diterbitkan'), findsNothing);
      expect(
        find.text(
          'Tryout ini sudah ditutup, jadi peserta tidak bisa mulai mengerjakan. '
          'Yang sudah mengerjakan bisa melihat lagi hasil dan pembahasan yang sudah dirilis.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Terbitkan').last);
      await tester.pumpAndSettle();
      expect(repo.pembaruan, [
        {'status': 'terbit'},
      ]);
    });

    testWidgets('waktu tutup sudah lewat dan pesertanya belum bisa diperiksa: tidak diterbitkan', (tester) async {
      final repo = await _pasang(tester, ValueNotifier(_ujianLain(durasiMenit: [30])));
      repo.galatPeserta = FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');
      await tekanTerbitkan(tester);
      expect(find.textContaining('Belum bisa memeriksa peserta. '), findsOneWidget);
      expect(repo.pembaruan, isEmpty);
    });

    testWidgets('durasi subtes yang tidak masuk akal ditolak', (tester) async {
      final repo = await _pasang(tester, ValueNotifier(_ujianLain(durasiMenit: [0, 30, 241])), sekarang: DateTime.utc(2027, 4, 20));
      await tekanTerbitkan(tester);
      expect(find.text('• Durasi Subtes 1 harus 1 sampai 240 menit.\n• Durasi Subtes 3 harus 1 sampai 240 menit.'), findsOneWidget);
      expect(repo.pembaruan, isEmpty);
    });

    testWidgets('konfirmasinya menyebut siapa yang melihat dan kapan bisa dikerjakan', (tester) async {
      for (final (programId, sekarang, isi) in [
        (null, DateTime.utc(2027, 4, 20), 'Peserta akan melihat tryout ini dan bisa mengerjakannya mulai Sabtu, 1 Mei 2027, 07.00 WIB.'),
        ('p1', DateTime.utc(2027, 5, 1, 1), 'Peserta program ini akan melihat tryout ini dan bisa langsung mengerjakannya sampai Minggu, 2 Mei 2027, 07.00 WIB.'),
      ]) {
        final repo = await _pasang(tester, ValueNotifier(_ujianLain(programId: programId, durasiMenit: [30])), sekarang: sekarang);
        await tekanTerbitkan(tester);
        expect(find.text(isi), findsOneWidget);
        await tester.tap(find.widgetWithText(FilledButton, 'Terbitkan').last);
        await tester.pumpAndSettle();
        expect(repo.pembaruan, [
          {'status': 'terbit'},
        ]);
      }
    });

    testWidgets('jendela yang lebih pendek dari total durasi diperingatkan, tetapi tetap bisa diterbitkan', (tester) async {
      final repo = await _pasang(
        tester,
        ValueNotifier(_ujianLain(tutup: DateTime.utc(2027, 5, 1, 0, 10), durasiMenit: [30])),
        sekarang: DateTime.utc(2027, 4, 20),
      );
      await tekanTerbitkan(tester);
      expect(
        find.textContaining(
          'Jendela tryout 10 menit lebih pendek dari total durasi subtes 30 menit. Subtes terakhir akan terpotong saat tryout ditutup.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Terbitkan').last);
      await tester.pumpAndSettle();
      expect(repo.pembaruan, [
        {'status': 'terbit'},
      ]);
    });
  });

  testWidgets('jadwal membandingkan jendela tryout dengan total durasi subtes, mengikuti yang sedang disunting', (tester) async {
    const terpotong = 'Subtes terakhir akan terpotong saat tryout ditutup.';
    final ujian = ValueNotifier(_ujianLain(buka: DateTime.utc(2027, 5, 1, 1), tutup: DateTime.utc(2027, 5, 1, 3), durasiMenit: [90, 105]));
    await _pasang(tester, ujian);
    expect(find.text('Total durasi subtes 3 jam 15 menit. Jendela tryout 2 jam. $terpotong'), findsOneWidget);
    await _pilihTanggal(tester, 'Ditutup', 3);
    expect(find.text('Total durasi subtes 3 jam 15 menit. Jendela tryout 2 hari 2 jam.'), findsOneWidget);
    expect(find.text('Ada perubahan yang belum disimpan.'), findsOneWidget);

    ujian.value = _ujianLain();
    await tester.pumpAndSettle();
    expect(find.textContaining('Total durasi subtes'), findsNothing, reason: 'belum ada subtes');
  });

  group('batas pelanggaran diubah selagi tryout berjalan (A-227)', () {
    const judul = 'Perketat batas pelanggaran sekarang?';
    final sekarang = DateTime.utc(2027, 5, 5);
    Ujian ujian(PengaturanUjian pengaturan, {bool terbit = true}) =>
        _ujianLain(terbit: terbit, tutup: DateTime.utc(2027, 5, 10), pengaturan: pengaturan);

    Future<void> pilihBatas(WidgetTester tester, String batas) async {
      await tester.tap(find.byType(DropdownButton<int>));
      await tester.pumpAndSettle();
      await tester.tap(find.text(batas).last);
      await tester.pumpAndSettle();
      await tester.tap(_simpan);
      await tester.pumpAndSettle();
    }

    testWidgets('dinyalakan atau diturunkan: ditanyakan dulu, dan Batal tidak menyimpan apa pun', (tester) async {
      for (final awal in [0, 10]) {
        final repo = await _pasang(tester, ValueNotifier(ujian(PengaturanUjian(batasPelanggaran: awal))), sekarang: sekarang);
        await pilihBatas(tester, '3 pelanggaran');
        expect(find.text(judul), findsOneWidget, reason: 'dari $awal');
        expect(
          find.text(
            'Tryout sedang berjalan. Subtes peserta yang catatannya sudah mencapai 3 pelanggaran langsung dikumpulkan saat dilanjutkan. '
            'Halaman soal yang sedang terbuka tetap memakai batas lama.',
          ),
          findsOneWidget,
        );
        await tester.tap(find.text('Batal'));
        await tester.pumpAndSettle();
        expect(repo.pembaruan, isEmpty);
        await tester.tap(_simpan);
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Perketat batas'));
        await tester.pumpAndSettle();
        expect(repo.pembaruan, [
          {
            'pengaturan.pengawasan': {'aktif': true, 'batasPelanggaran': 3, 'layarPenuh': false},
          },
        ]);
      }
    });

    testWidgets('tidak ditanyakan bila batasnya dilonggarkan, atau tryoutnya draf, belum dibuka, atau sudah ditutup', (tester) async {
      for (final (awal, terbit, kini, batas) in [
        (3, true, sekarang, '5 pelanggaran'),
        (3, true, sekarang, 'Hanya dicatat'),
        (0, false, sekarang, '3 pelanggaran'),
        (0, true, DateTime.utc(2027, 4, 30), '3 pelanggaran'),
        (0, true, DateTime.utc(2027, 5, 11), '3 pelanggaran'),
      ]) {
        final repo = await _pasang(tester, ValueNotifier(ujian(PengaturanUjian(batasPelanggaran: awal), terbit: terbit)), sekarang: kini);
        await pilihBatas(tester, batas);
        expect(find.text(judul), findsNothing, reason: '$awal ke $batas');
        expect(repo.pembaruan, hasLength(1));
      }
    });
  });

  group('waktu tutup dimajukan melewati sekarang', () {
    const judul = 'Tutup tryout sekarang?';
    final sekarang = DateTime.utc(2027, 5, 5);
    Ujian buka({bool terbit = true, DateTime? buka}) => _ujianLain(terbit: terbit, buka: buka, tutup: DateTime.utc(2027, 5, 10));

    /// Ganti tanggal tutup ke 4 Mei (07.00 WIB, sehari sebelum [sekarang]) lalu tekan Simpan.
    Future<void> tutupKemarin(WidgetTester tester) async {
      await _pilihTanggal(tester, 'Ditutup', 4);
      await tester.tap(_simpan);
      await tester.pumpAndSettle();
    }

    testWidgets('tryout yang sedang buka: ditanyakan dulu, menyebut jumlah yang sedang mengerjakan', (tester) async {
      Sesi sesi(String uid, String? aktif) => Sesi(id: 'u1_$uid', uid: uid, ujianId: 'u1', subtesAktif: aktif);
      for (final (daftar, akhir) in [
        ([sesi('a', 's0'), sesi('b', 's0'), sesi('c', null)], '2 peserta tercatat sedang mengerjakan. Yang waktunya belum habis tetap mendapat sisa waktu subtesnya.'),
        ([sesi('c', null)], 'Tidak ada peserta yang sedang mengerjakan.'),
      ]) {
        final repo = await _pasang(tester, ValueNotifier(buka()), sekarang: sekarang, sesi: daftar);
        await tutupKemarin(tester);
        expect(find.text(judul), findsOneWidget);
        expect(find.text('Peserta yang belum mulai tidak bisa mengerjakan lagi. $akhir'), findsOneWidget);
        await tester.tap(find.text('Batal'));
        await tester.pumpAndSettle();
        expect(repo.pembaruan, isEmpty);
        expect(find.text('Ada perubahan yang belum disimpan.'), findsOneWidget);

        await tester.tap(_simpan);
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Tutup sekarang'));
        await tester.pumpAndSettle();
        expect(repo.pembaruan, [
          {'tutup': Timestamp.fromDate(DateTime.utc(2027, 5, 4))},
        ]);
      }
    });

    testWidgets('jumlah peserta belum terbaca: tetap ditanyakan tanpa angka', (tester) async {
      final repo = await _pasang(tester, ValueNotifier(buka()), sekarang: sekarang, sesi: null);
      await tutupKemarin(tester);
      expect(
        find.text('Peserta yang belum mulai tidak bisa mengerjakan lagi. Peserta yang sedang mengerjakan tetap mendapat sisa waktu subtesnya.'),
        findsOneWidget,
      );
      expect(repo.pembaruan, isEmpty);
    });

    testWidgets('tidak ditanyakan untuk draf, tryout yang sudah ditutup, dan waktu tutup yang masih di depan', (tester) async {
      for (final (ujian, kini) in [
        (buka(terbit: false), sekarang),
        (buka(), DateTime.utc(2027, 5, 11)),
        (buka(), DateTime.utc(2027, 5, 3)),
        (buka(buka: DateTime.utc(2027, 5, 3)), DateTime.utc(2027, 5, 2)),
      ]) {
        final repo = await _pasang(tester, ValueNotifier(ujian), sekarang: kini);
        await tutupKemarin(tester);
        expect(find.text(judul), findsNothing);
        expect(repo.pembaruan, hasLength(1));
      }
    });
  });

  group('siapa yang boleh mengerjakan', () {
    Program program(String id, JenisProgram jenis, String judul, {bool terbit = true}) =>
        Program(id: id, jenis: jenis, judul: judul, terbit: terbit, buka: DateTime.utc(2027), tutup: DateTime.utc(2027, 2));
    final daftar = [
      program('aktif', JenisProgram.bimbel, 'Bimbel 2027'),
      program('draf', JenisProgram.bimbel, 'Bimbel 2028', terbit: false),
      program('seminar', JenisProgram.seminar, 'Seminar 2027'),
    ];
    final pilihan = find.byType(DropdownButtonFormField<String?>);

    testWidgets('hanya program bimbel yang ditawarkan, dan yang tidak sedang terbit ditandai', (tester) async {
      final repo = await _pasang(tester, ValueNotifier(_ujianLain(programId: null)), program: daftar);
      await tester.tap(pilihan);
      await tester.pumpAndSettle();
      expect(find.textContaining('Seminar 2027'), findsNothing);
      expect(find.text('Hanya peserta diterima: Bimbel 2028 (belum terbit atau sudah selesai)'), findsOneWidget);
      await tester.tap(find.text('Hanya peserta diterima: Bimbel 2027').last);
      await tester.pumpAndSettle();
      await tester.tap(_simpan);
      await tester.pumpAndSettle();
      expect(repo.pembaruan, [
        {'programId': 'aktif'},
      ]);
    });

    testWidgets('tryout yang terlanjur dibatasi ke seminar: terlihat tidak didukung dan tidak bisa diterbitkan', (tester) async {
      final repo = await _pasang(
        tester,
        ValueNotifier(_ujianLain(programId: 'seminar', durasiMenit: [30])),
        program: daftar,
        sekarang: DateTime.utc(2027, 4, 20),
      );
      expect(find.text('Tidak didukung: Seminar 2027'), findsOneWidget);
      expect(
        find.text('Peserta seminar tidak bisa melihat tryout khusus program. Pilih program bimbel atau semua siswa.'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Terbitkan'));
      await tester.pumpAndSettle();
      expect(find.text('• Tryout khusus program hanya untuk program bimbel. Ganti pilihannya di bagian Peserta.'), findsOneWidget);
      await tester.tap(find.text('Mengerti'));
      await tester.pumpAndSettle();
      expect(repo.pembaruan, isEmpty);

      await tester.tap(pilihan);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Semua siswa yang punya akun').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('Peserta seminar tidak bisa melihat'), findsNothing);
      await tester.tap(_simpan);
      await tester.pumpAndSettle();
      expect(repo.pembaruan, [
        {'programId': null},
      ]);
    });
  });

  testWidgets('status tryout memakai kata peserta', (tester) async {
    final repo = await _pasang(tester, ValueNotifier(_ujianLain(terbit: true)));
    expect(find.text('Peserta bisa melihat tryout ini.'), findsOneWidget);
    for (final (ada, isi) in [
      (false, 'Tryout akan disembunyikan dari peserta.'),
      (true, 'Sudah ada peserta yang mengerjakan. Tryout akan disembunyikan dari peserta, dan mereka tidak bisa melanjutkan.'),
    ]) {
      repo.pesertaAda = ada;
      await tester.tap(find.widgetWithText(OutlinedButton, 'Jadikan draf'));
      await tester.pumpAndSettle();
      expect(find.text(isi), findsOneWidget);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
    }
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
