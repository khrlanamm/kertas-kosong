import 'dart:io';
import 'dart:ui' show Tristate;

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/model_presensi.dart' show Skor;
import 'package:portal/halaman/bimbel/admin/jadwal/grid_fase.dart' show SelJadwal;
import 'package:portal/halaman/bimbel/admin/jadwal/kerangka_dialog.dart';
import 'package:portal/halaman/bimbel/admin/jadwal/model_jadwal.dart' show KeadaanSel;
import 'package:portal/halaman/bimbel/admin/penempatan/sel_penempatan.dart';
import 'package:portal/halaman/bimbel/admin/peringkat/baris_peringkat.dart';
import 'package:portal/halaman/bimbel/admin/peringkat/susunan_peringkat.dart' show susunPapan;
import 'package:portal/halaman/bimbel/admin/widget_program.dart';
import 'package:portal/halaman/bimbel/peserta/panel_absen.dart' show PilihanPertemuan;
import 'package:portal/widget/kotak_nomor.dart';
import 'package:portal/widget/merek.dart';

import '../bantu/bantu_telusur.dart';

// Tombol yang membungkus dirinya dengan Semantics(excludeSemantics: true) membuang aksi tap dan tanda fokus milik tombol itu, jadi
// kontrol suara, Switch Access, dan pembaca layar tidak bisa mengaktifkannya atau tertinggal di tombol sebelumnya saat Tab ditekan
// (tes widget berbasis pointer tidak melihatnya). Tes ini memeriksa pohon semantik: tombol harus punya aksi tap, aksi itu memanggil
// callback, tombol nonaktif tidak punya aksi, dan fokus papan ketik terbaca.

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
      final tombol = _berlabel('Mulai: belum dipilih');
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
      final data = _data(_berlabel('Mulai: belum dipilih'));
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
      final tombol = _berlabel(RegExp(r'^Buka: '));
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
      final data = _data(_berlabel('Buka: belum diatur'));
      expect(data.hasAction(SemanticsAction.tap), isFalse);
      expect(data.flagsCollection.isEnabled, Tristate.isFalse);
    });
  });

  group('satu-satunya aksi di kartunya: simpulnya tetap sebesar tombolnya', () {
    // Tanpa simpul sendiri, tombolnya menyatu dengan kartu: pembaca layar ponsel mengetuk titik tengah kartu, bukan tombolnya.
    Future<void> periksa(WidgetTester tester, Widget tombol, Pattern label) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _pasang(
        tester,
        Card(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [const Text('Program berakhir'), const Text('Sesudah tanggal ini program tidak bisa diubah.'), tombol, const SizedBox(height: 80)],
          ),
        ),
      );
      final simpul = _berlabel(label);
      expect(simpul, findsOneWidget);
      expect(kotakSimpul(simpul.evaluate().single), rectMoreOrLessEquals(tester.getRect(find.byType(OutlinedButton))));
    }

    _ujiSemantik('TombolTanggal', (tester) => periksa(tester, TombolTanggal(label: 'Berakhir', nilai: null, padaPilih: () {}), 'Berakhir: belum dipilih'));
    _ujiSemantik('TombolWaktu', (tester) => periksa(tester, TombolWaktu(label: 'Buka', nilai: null, padaPilih: () {}), 'Buka: belum diatur'));
    _ujiSemantik(
      'TombolIsian',
      (tester) => periksa(tester, TombolIsian(label: 'Tanggal', nilai: null, ikon: Icons.event_outlined, padaTekan: () {}), 'Tanggal: belum dipilih'),
    );

    test('setiap Semantics(button: true) di lib punya simpul sendiri', () {
      final pembungkus = RegExp(r'(?<![A-Za-z0-9_])Semantics\(\s*(?:container: true,\s*)?button: true');
      var jumlah = 0;
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
        final isi = f.readAsLinesSync().where((b) => !b.trimLeft().startsWith('//')).join('\n');
        for (final m in pembungkus.allMatches(isi)) {
          jumlah++;
          expect(m[0], contains('container: true'), reason: '${f.path}: ${isi.substring(m.start, m.start + 120)}');
        }
      }
      expect(jumlah, RegExp(r'\bbutton: true').allMatches([
        for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart')))
          f.readAsLinesSync().where((b) => !b.trimLeft().startsWith('//')).join('\n'),
      ].join('\n')).length, reason: 'ada `button: true` yang bukan argumen pertama Semantics, jadi tidak ikut diperiksa');
    });
  });

  group('fokus papan ketik terbaca di tombol yang punya nama sendiri', () {
    void kosong() {}
    final kasus = <(String, Widget, String)>[
      ('TombolTanggal', TombolTanggal(label: 'Mulai', nilai: '2027-01-31', padaPilih: kosong), 'Mulai: 31 Januari 2027'),
      ('TombolWaktu', TombolWaktu(label: 'Buka', nilai: null, padaPilih: kosong), 'Buka: belum diatur'),
      ('TombolIsian', TombolIsian(label: 'Tanggal', nilai: null, ikon: Icons.event_outlined, padaTekan: kosong), 'Tanggal: belum dipilih'),
      (
        'SelPenempatan',
        SelPenempatan(judul: 'Tentor kelas A', orang: const [], adaSlot: true, berubah: false, aktif: true, padaPilih: kosong, padaHapus: (_) {}, kunci: 'k'),
        'Pilih orang untuk Tentor kelas A',
      ),
      (
        'SelJadwal',
        SelJadwal(keadaan: const KeadaanSel(id: 'A_pu_1', ada: true), nama: 'Kelas A, Mapel PU, Fase 1', padaTekan: kosong),
        'Kelas A, Mapel PU, Fase 1. belum dijadwalkan',
      ),
      ('BarisPeringkat', BarisPeringkat(baris: susunPapan([const Skor(uid: 'u1', nama: 'Budi')]).single, identitas: null, padaRiwayat: kosong, padaKoreksi: kosong), 'Koreksi poin Budi'),
      ('PilihanPertemuan', PilihanPertemuan(judul: 'Penalaran Umum', keterangan: 'Kelas A', terpilih: false, onPilih: kosong), 'Penalaran Umum. Kelas A'),
      ('KotakNomor', KotakNomor(nomor: 3, keterangan: 'Draf', onTap: kosong), 'Soal 3, Draf'),
      ('MerekTautan', MerekTautan(padaKetuk: kosong), 'Komunitas Kertas Kosong, ke beranda'),
    ];
    for (final (nama, tombol, label) in kasus) {
      _ujiSemantik(nama, (tester) async {
        await _pasang(tester, tombol);
        final simpul = _berlabel(label);
        expect(_data(simpul).flagsCollection.isFocused, Tristate.isFalse, reason: 'bisa difokus, dan belum difokus');
        expect(_data(simpul).hasAction(SemanticsAction.tap), isTrue);
        while (_data(simpul).flagsCollection.isFocused != Tristate.isTrue) {
          final dulu = FocusManager.instance.primaryFocus;
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          expect(FocusManager.instance.primaryFocus, isNot(dulu), reason: 'Tab tidak lagi berpindah');
        }
      });
    }

    // Aksi yang dipasang lagi di pembungkus (`onTap`) menandakan semantik tombolnya sendiri dibuang.
    test('tombol dan tautan di lib tidak membuang semantik isinya; yang disembunyikan hanya anak InkWell', () {
      final argumen = RegExp(r'(?<![A-Za-z0-9_])Semantics\(((?:(?!\bchild:)[\s\S])*?)\bchild:');
      final pelanggar = [
        for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart')))
          for (final m in argumen.allMatches(f.readAsStringSync()))
            if (RegExp(r'\bonTap:').hasMatch(m[1]!) || m[1]!.contains('excludeSemantics: true') && RegExp(r'\b(button|link):').hasMatch(m[1]!))
              '${f.path}: ${m[1]!.trim().replaceAll(RegExp(r'\s+'), ' ')}',
      ];
      expect(pelanggar, isEmpty);
    });
  });

  // Pembaca layar juga menyajikan tombol sebagai daftar nama, dan pindah antar-tombol dengan Tab: lima "Hapus" tidak bisa dibedakan.
  test('tombol di baris dan kartu daftar menyebut sasarannya (A-205)', () {
    const umum = [
      'Buka', 'Buka tautan', 'Buka berkas', 'Unduh', 'Ubah', 'Hapus', 'Tolak', 'Terima', 'Detail', 'Lihat detail', 'Tonton', 'Tandai hadir', 'Hapus hadir',
      'Ubah keputusan', 'Chat WhatsApp', 'Email', 'Instagram', 'TikTok',
    ];
    // Satu kartu per layar, atau judul kartunya sudah tajuk (header) tepat sebelum tombolnya.
    const dikecualikan = {
      'kartu_konsultasi.dart KartuKonsultasi: Buka',
      'pesan_penerimaan.dart _KartuPesanPenerimaan: Ubah',
      'pesan_penerimaan.dart _KartuPesanPenerimaan: Hapus',
      'kartu_pertemuan.dart KartuPertemuan: Detail',
    };
    // Belum bersasaran; daftarnya hanya boleh berkurang.
    const belum = {
      'daftar_materi.dart _ItemMateri: Buka tautan',
      'kartu_info.dart _BarisRekaman: Tonton',
      'beranda_tentor.dart _BarisPertemuan: Lihat detail',
    };
    final kelas = RegExp(r'^class (_?(?:Baris|Kartu|Item)\w*)', multiLine: true);
    final tombol = RegExp(r'(?:Filled|Outlined|Text|Elevated)Button(?:\.\w+)?\(');
    final teks = RegExp("Text\\('(${umum.map(RegExp.escape).join('|')})'\\)");
    final ketemu = <String>{};
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      final isi = f.readAsLinesSync().where((b) => !b.trimLeft().startsWith('//')).join('\n');
      for (final m in kelas.allMatches(isi)) {
        final nama = m[1]!.replaceFirst(RegExp(r'State$'), '');
        // Kelas di berkas ini ditutup kurung kurawal di awal baris.
        final badan = isi.substring(m.start, isi.indexOf('\n}', m.start));
        for (final b in tombol.allMatches(badan)) {
          var dalam = 1;
          var i = b.end;
          for (; dalam > 0 && i < badan.length; i++) {
            if (badan[i] == '(') dalam++;
            if (badan[i] == ')') dalam--;
          }
          for (final t in teks.allMatches(badan.substring(b.start, i))) {
            ketemu.add('${f.uri.pathSegments.last} $nama: ${t[1]}');
          }
        }
      }
    }
    expect(ketemu, {...dikecualikan, ...belum}, reason: "pasang Text('Hapus', semanticsLabel: 'Hapus \$nama')");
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
