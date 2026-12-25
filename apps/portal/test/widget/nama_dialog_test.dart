import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/providers_bimbel.dart' show fungsiBimbelProvider;
import 'package:portal/data/model.dart';
import 'package:portal/halaman/admin/pengguna/detail_pengguna.dart';
import 'package:portal/halaman/bimbel/admin/jadwal/kerangka_dialog.dart';
import 'package:portal/halaman/bimbel/admin/penempatan/pemilih_orang.dart';
import 'package:portal/halaman/bimbel/admin/pendaftar/panel_detail.dart';
import 'package:portal/util/admin/data_pengguna.dart';
import 'package:portal/widget/bimbel/panduan_foto.dart';
import 'package:portal/widget/bimbel/potong_foto.dart';
import 'package:portal/widget/pilih_negara.dart';

import '../bimbel/admin/pendaftar/bantu_seleksi.dart';
import '../bimbel/bantu/fake_fungsi_bimbel.dart';

// Dialog buatan sendiri (`Dialog(` dan `Dialog.fullscreen(`) harus bernama untuk pembaca layar, dan isinya terbaca satu per
// satu. Tanpa nama, mesin web membuang semua teks yang menyatu ke simpul dialognya. AlertDialog sudah mengurusnya sendiri.
// Semantik menyala secara bawaan di `testWidgets`.

/// Simpul berperan dialog yang bernama [judul]. Namanya harus di simpul itu sendiri: simpul lain yang bernama di dalamnya diabaikan
/// mesin web, dan pembaca layar hanya menyebut "dialog".
SemanticsFinder _dialogBernama(String judul) => find.semantics.byPredicate(
  (n) => n.role == SemanticsRole.dialog && n.flagsCollection.namesRoute && n.label == judul,
  describeMatch: (_) => 'dialog bernama "$judul"',
);

SemanticsFinder _judulTerbaca(String judul) =>
    find.semantics.byPredicate((n) => n.label == judul && n.flagsCollection.isHeader, describeMatch: (_) => 'judul "$judul"');

/// Halaman dengan tombol "buka" yang menjalankan [buka]. [ponsel] memilih 390 x 844 atau 1280 x 800.
Future<void> _pasang(WidgetTester tester, void Function(BuildContext context) buka, {bool ponsel = true, Size? ukuran}) async {
  tester.view.physicalSize = ukuran ?? (ponsel ? const Size(390, 844) : const Size(1280, 800));
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [fungsiBimbelProvider.overrideWithValue(FakeFungsiBimbel())],
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(onPressed: () => buka(context), child: const Text('buka')),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('buka'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  for (final ponsel in [true, false]) {
    final layar = ponsel ? 'ponsel' : 'desktop';

    testWidgets('Pilih negara ($layar)', (tester) async {
      tester.view.physicalSize = ponsel ? const Size(390, 844) : const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: KolomNegara(nilai: null, daftar: const ['Jepang', 'Malaysia'], onChanged: (_) {}, pesanKosong: 'Pilih negara.'),
          ),
        ),
      );
      await tester.tap(find.byType(InkWell).first);
      await tester.pumpAndSettle();
      expect(_dialogBernama('Pilih negara'), findsOne);
      expect(find.semantics.byLabel('Jepang'), findsOne);
    });

    testWidgets('detail pengguna memakai nama orangnya ($layar)', (tester) async {
      const orang = Pengguna(uid: 's1', nama: 'Budi Siswa', email: 'budi@contoh.id', peran: Peran.siswa);
      await _pasang(tester, (c) => tampilkanDetailPengguna(c, const BarisPengguna(pengguna: orang)), ponsel: ponsel);
      expect(_dialogBernama('Budi Siswa'), findsOne);
      expect(find.semantics.byLabel('Email'), findsOne);
      expect(find.semantics.byLabel('budi@contoh.id'), findsOne);
    });

    testWidgets('pemilih orang memakai judulnya ($layar)', (tester) async {
      await _pasang(
        tester,
        (c) => pilihOrangPenempatan(
          c,
          judul: 'Pilih tentor kelas A',
          mapelId: 'pk',
          program: programBimbel(),
          kandidat: const [],
          sudahDitempatkan: const [],
          pesanKosong: 'Belum ada tentor yang diterima.',
          jumlahMenunggu: 2,
        ),
        ponsel: ponsel,
      );
      expect(_dialogBernama('Pilih tentor kelas A'), findsOne);
      expect(find.semantics.byLabel('2 pendaftar lain masih menunggu keputusan dan belum bisa dipilih.'), findsOne);
    });

    testWidgets('detail pendaftar ($layar)', (tester) async {
      await pasang(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => bukaPanelDetail(context, programId: pid, uid: 'p1', urutan: const ['p1']),
            child: const Text('buka'),
          ),
        ),
        siapkan: (repo) {
          repo.isiProgram(pid, programBimbel());
          repo.isiPendaftarProgram(pid, [buatPeserta('p1')]);
          repo.isiCatatanInternal(pid, 'p1', null);
        },
        lebar: ponsel ? 390 : 1280,
        tinggi: ponsel ? 844 : 800,
      );
      await tester.tap(find.text('buka'));
      await tester.pumpAndSettle();
      expect(_dialogBernama('Detail pendaftar'), findsOne);
      expect(_judulTerbaca('Siti Aminah'), findsOne);
      expect(find.semantics.byLabel('Menunggu'), findsOne);
    });
  }

  testWidgets('detail pengguna tanpa nama tetap bernama', (tester) async {
    const orang = Pengguna(uid: 's1', nama: '', email: 'budi@contoh.id', peran: Peran.siswa);
    await _pasang(tester, (c) => tampilkanDetailPengguna(c, const BarisPengguna(pengguna: orang)));
    expect(_dialogBernama('Detail pengguna'), findsOne);
  });

  testWidgets('kerangka dialog jadwal memakai judulnya, dan isinya terbaca sendiri', (tester) async {
    await _pasang(
      tester,
      (c) => showDialog<void>(
        context: c,
        builder: (_) => const KerangkaDialog(judul: 'Ubah pertemuan', subjudul: 'Kelas A, Senin', isi: Text('Isi dialog.'), aksi: []),
      ),
    );
    expect(_dialogBernama('Ubah pertemuan'), findsOne);
    expect(_judulTerbaca('Ubah pertemuan'), findsOne);
    expect(find.semantics.byLabel('Kelas A, Senin'), findsOne);
    expect(find.semantics.byLabel('Isi dialog.'), findsOne);
  });

  testWidgets('Contoh foto', (tester) async {
    await _pasang(tester, tampilkanPanduanFoto);
    expect(_dialogBernama('Contoh foto'), findsOne);
    expect(_judulTerbaca('Contoh foto'), findsOne);
    expect(find.semantics.byLabel(RegExp('^Foto dipotong persegi saat diunggah')), findsOne);
  });

  final bukanGambar = Uint8List.fromList([0xff, 0xd8, 0xff, 0xe0, 1, 2, 3, 4]);

  SemanticsData dataPenggeser() {
    final f = find.semantics.byPredicate((n) => !n.isMergedIntoParent && n.getSemanticsData().flagsCollection.isSlider, describeMatch: (_) => 'penggeser');
    expect(f, findsOne);
    return f.evaluate().single.getSemanticsData();
  }

  // Ponsel tegak menyusun ke bawah, ponsel mendatar menaruh kendali di kanan: dua susunan, isi yang sama.
  for (final (nama, ukuran) in [('tegak', const Size(390, 844)), ('mendatar', const Size(844, 390))]) {
    testWidgets('Potong foto ($nama): petunjuk, ukuran hasil, peringatan, dan penggeser terbaca', (tester) async {
      await _pasang(
        tester,
        (c) => tampilkanPotongFoto(c, pratinjau: (bytes: bukanGambar, lebar: 400, tinggi: 300, tipe: 'image/jpeg'), sisiTerpendek: 300),
        ukuran: ukuran,
      );
      expect(_dialogBernama('Potong foto'), findsOne);
      expect(_judulTerbaca('Potong foto'), findsOne);
      expect(find.semantics.byLabel('Geser dan perbesar foto. Wajah kira-kira di dalam garis bulat; sisakan ruang di atas kepala dan bahu.'), findsOne);
      expect(find.semantics.byLabel('Hasil: 300 x 300 piksel'), findsOne);
      expect(find.semantics.byLabel('Foto ini kecil, hasilnya bisa kurang tajam untuk diposting. Pakai foto yang lebih besar bila ada.'), findsOne);
      expect(dataPenggeser().label, 'Perbesaran foto');
    });
  }

  testWidgets('Potong foto: penggeser yang aktif bernama, menyebut perbesarannya, dan bisa digeser pembaca layar', (tester) async {
    await _pasang(tester, (c) => tampilkanPotongFoto(c, pratinjau: (bytes: bukanGambar, lebar: 400, tinggi: 300, tipe: 'image/jpeg'), sisiTerpendek: 3024));
    final data = dataPenggeser();
    expect(data.label, 'Perbesaran foto');
    expect(data.value, 'Perbesaran foto 1,0 kali', reason: 'mesin web tidak menulis label penggeser, hanya nilainya');
    expect(data.hasAction(SemanticsAction.increase), isTrue);
  });

  test('setiap Dialog di lib langsung berisi NamaDialog', () {
    // Tidak kena: AlertDialog, SimpleDialog, KerangkaDialog, showDialog, dan nama metode yang berakhiran Dialog.
    final pola = RegExp(r'(?<![A-Za-z0-9_])Dialog(?:\.fullscreen)?\((?:[^()]|\([^()]*\))*?child:\s*(?:const\s+)?(\w+)\(');
    final pemakaian = RegExp(r'(?<![A-Za-z0-9_])Dialog(?:\.fullscreen)?\(');
    var jumlah = 0;
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      final isi = f.readAsLinesSync().where((b) => !b.trimLeft().startsWith('//')).join('\n');
      for (final m in pemakaian.allMatches(isi)) {
        jumlah++;
        expect(pola.matchAsPrefix(isi, m.start)?.group(1), 'NamaDialog', reason: '${f.path}: ${isi.substring(m.start, m.start + 60)}');
      }
    }
    expect(jumlah, greaterThan(10));
  });
}
