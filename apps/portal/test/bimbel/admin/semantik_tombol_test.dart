import 'dart:ui' show Tristate;

import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/halaman/bimbel/admin/jadwal/kerangka_dialog.dart';
import 'package:portal/halaman/bimbel/admin/penempatan/sel_penempatan.dart';
import 'package:portal/halaman/bimbel/admin/widget_program.dart';

// Tombol yang membungkus dirinya dengan Semantics(excludeSemantics: true) membuang aksi tap milik tombol itu, jadi kontrol
// suara, Switch Access, dan pembaca layar tidak bisa mengaktifkannya (tes widget berbasis pointer tidak melihatnya). Tes ini
// memeriksa pohon semantik: tombol harus punya aksi tap, aksi itu memanggil callback, dan tombol nonaktif tidak punya aksi.

/// Tes dengan semantik menyala; pegangannya harus dilepas sebelum tes selesai.
void _ujiSemantik(String nama, Future<void> Function(WidgetTester tester) isi) {
  testWidgets(nama, (tester) async {
    final handle = tester.ensureSemantics();
    try {
      await isi(tester);
    } finally {
      handle.dispose();
    }
  });
}

Future<void> _pasang(WidgetTester tester, Widget isi) => tester.pumpWidget(
  MaterialApp(
    home: Scaffold(body: Center(child: isi)),
  ),
);

SemanticsData _data(SemanticsFinder f) {
  expect(f, findsOneWidget);
  return f.evaluate().single.getSemanticsData();
}

SemanticsFinder _berlabel(Pattern label) => find.semantics.byLabel(label);

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('SelPenempatan: tombol Pilih orang', () {
    Widget sel({required VoidCallback padaPilih, List<OrangSel> orang = const []}) => SelPenempatan(
      judul: 'Tentor kelas A',
      orang: orang,
      adaSlot: true,
      berubah: false,
      aktif: true,
      padaPilih: padaPilih,
      padaHapus: (_) {},
      kunci: 'A_pk_tentor',
    );

    _ujiSemantik('punya aksi tap semantik, label menyebut sel, dan aksinya memanggil padaPilih', (tester) async {
      var dipilih = 0;
      await _pasang(tester, sel(padaPilih: () => dipilih++));
      final tombol = _berlabel('Pilih orang untuk Tentor kelas A');
      final data = _data(tombol);
      expect(data.hasAction(SemanticsAction.tap), isTrue, reason: 'pembaca layar dan kontrol suara mengaktifkan tombol lewat aksi tap');
      expect(data.flagsCollection.isButton, isTrue);
      tester.semantics.tap(tombol);
      await tester.pump();
      expect(dipilih, 1);
    });

    _ujiSemantik('label mengikuti isi sel (Ganti) dan tetap bisa diaktifkan', (tester) async {
      var dipilih = 0;
      await _pasang(tester, sel(padaPilih: () => dipilih++, orang: const [(uid: 'u1', nama: 'Budi Contoh', cocok: true, nomor: 1)]));
      final tombol = _berlabel('Ganti orang untuk Tentor kelas A');
      expect(_data(tombol).hasAction(SemanticsAction.tap), isTrue);
      tester.semantics.tap(tombol);
      await tester.pump();
      expect(dipilih, 1);
    });
  });

  group('TombolTanggal dan TombolWaktu (editor program)', () {
    _ujiSemantik('TombolTanggal aktif: aksi tap ada dan memanggil padaPilih', (tester) async {
      var dipilih = 0;
      await _pasang(tester, TombolTanggal(label: 'Mulai', nilai: null, padaPilih: () => dipilih++));
      final tombol = _berlabel('Mulai, belum dipilih');
      final data = _data(tombol);
      expect(data.hasAction(SemanticsAction.tap), isTrue);
      expect(data.flagsCollection.isEnabled, Tristate.isTrue);
      tester.semantics.tap(tombol);
      await tester.pump();
      expect(dipilih, 1);
    });

    _ujiSemantik('TombolTanggal nonaktif: tanpa aksi tap dan ditandai nonaktif', (tester) async {
      var dipilih = 0;
      await _pasang(tester, TombolTanggal(label: 'Mulai', nilai: null, aktif: false, padaPilih: () => dipilih++));
      final data = _data(_berlabel('Mulai, belum dipilih'));
      expect(data.hasAction(SemanticsAction.tap), isFalse);
      expect(data.flagsCollection.isEnabled, Tristate.isFalse);
      expect(dipilih, 0);
    });

    _ujiSemantik('TombolWaktu aktif: aksi tap ada dan memanggil padaPilih; tombol kosongkan punya aksi sendiri', (tester) async {
      var dipilih = 0;
      var dikosongkan = 0;
      await _pasang(
        tester,
        TombolWaktu(label: 'Buka', nilai: DateTime.utc(2027, 3, 5, 3), padaPilih: () => dipilih++, padaHapus: () => dikosongkan++),
      );
      final tombol = _berlabel(RegExp(r'^Buka, '));
      expect(_data(tombol).hasAction(SemanticsAction.tap), isTrue);
      tester.semantics.tap(tombol);
      await tester.pump();
      expect(dipilih, 1);
      // Tombol ikon memberi namanya lewat tooltip, bukan label.
      final kosongkan = find.semantics.byPredicate((n) => n.tooltip == 'Kosongkan Buka');
      expect(_data(kosongkan).hasAction(SemanticsAction.tap), isTrue);
      tester.semantics.tap(kosongkan);
      await tester.pump();
      expect(dikosongkan, 1);
    });

    _ujiSemantik('TombolWaktu nonaktif: tanpa aksi tap dan ditandai nonaktif', (tester) async {
      await _pasang(tester, TombolWaktu(label: 'Buka', nilai: null, aktif: false, padaPilih: () {}, padaHapus: () {}));
      final data = _data(_berlabel('Buka, belum diatur'));
      expect(data.hasAction(SemanticsAction.tap), isFalse);
      expect(data.flagsCollection.isEnabled, Tristate.isFalse);
    });
  });

  group('TombolIsian (dialog jadwal)', () {
    _ujiSemantik('aktif: aksi tap ada dan memanggil padaTekan', (tester) async {
      var ditekan = 0;
      await _pasang(tester, TombolIsian(label: 'Tanggal', nilai: '5 Maret 2027', ikon: Icons.event_outlined, padaTekan: () => ditekan++));
      final tombol = _berlabel('Tanggal: 5 Maret 2027');
      final data = _data(tombol);
      expect(data.hasAction(SemanticsAction.tap), isTrue);
      expect(data.flagsCollection.isEnabled, Tristate.isTrue);
      tester.semantics.tap(tombol);
      await tester.pump();
      expect(ditekan, 1);
    });

    _ujiSemantik('belum dipilih: label memberi tahu, aksi tap tetap ada', (tester) async {
      await _pasang(tester, TombolIsian(label: 'Jam mulai (WIB)', nilai: null, ikon: Icons.schedule, padaTekan: () {}));
      expect(_data(_berlabel('Jam mulai (WIB): belum dipilih')).hasAction(SemanticsAction.tap), isTrue);
    });

    _ujiSemantik('padaTekan null: tanpa aksi tap dan ditandai nonaktif', (tester) async {
      await _pasang(tester, const TombolIsian(label: 'Tanggal', nilai: '5 Maret 2027', ikon: Icons.event_outlined, padaTekan: null));
      final data = _data(_berlabel('Tanggal: 5 Maret 2027'));
      expect(data.hasAction(SemanticsAction.tap), isFalse);
      expect(data.flagsCollection.isEnabled, Tristate.isFalse);
    });
  });
}
