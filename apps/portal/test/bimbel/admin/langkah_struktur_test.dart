import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/halaman/bimbel/admin/langkah_struktur.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/tema.dart';
import 'package:portal/widget/spanduk.dart';

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fixture_bimbel.dart' show idProgramContoh, temaUji;
import 'bantu_langkah.dart';
import '../bantu/bantu_telusur.dart';

Finder _kolom(String label) => find.widgetWithText(TextField, label);
Finder get _simpan => find.widgetWithText(FilledButton, 'Simpan');
Finder get _tambahKelas => find.widgetWithText(OutlinedButton, 'Tambah kelas');
Finder get _tambahMapel => find.widgetWithText(OutlinedButton, 'Tambah mapel');
Finder get _tambahFase => find.widgetWithText(OutlinedButton, 'Tambah fase');

TextField _isian(WidgetTester tester, String label) => tester.widget<TextField>(_kolom(label));
String _teks(WidgetTester tester, String label) => _isian(tester, label).controller!.text;

/// Pesan merah di bawah satu kolom, atau null.
String? _galat(WidgetTester tester, String label) => _isian(tester, label).decoration!.errorText;

/// Langkah Struktur dengan ketujuh mapel UTBK yang belum pernah disimpan, jadi kolom Id-nya masih bisa diubah.
Future<PerekamSimpan> _pasangMapelBaru(WidgetTester tester) async {
  final r = await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf(timpa: {'mapel': <Object?>[]}))));
  await ketuk(tester, find.text('Pakai 7 mapel UTBK'));
  return r;
}

/// Font portal asli, supaya lebar teks terukur seperti di browser (font bawaan tes selebar 1 em per huruf).
Future<void> _muatFont() async {
  final pemuat = FontLoader(keluargaFont);
  for (final berkas in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    pemuat.addFont(File('assets/fonts/PlusJakartaSans-$berkas.ttf').readAsBytes().then(ByteData.sublistView));
  }
  await pemuat.load();
}

void main() {
  setUpAll(() async {
    await siapkanLokal();
    await _muatFont();
  });

  test('idMapelDari: huruf kecil dan angka saja, paling banyak 12 karakter', () {
    expect(idMapelDari('PU'), 'pu');
    expect(idMapelDari('Bahasa Inggris!'), 'bahasainggri');
    expect(idMapelDari('  '), '');
  });

  testWidgets('menampilkan kelas, mapel, fase, dan ringkasan jumlah pertemuan', (tester) async {
    await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf())));
    expect(find.text('Kelas A'), findsOneWidget);
    expect(find.text('Kelas B'), findsOneWidget);
    expect(find.text('Mapel 7'), findsOneWidget);
    expect(_kolom('Nama fase 3'), findsOneWidget);
    expect(_kolom('Nama fase 4'), findsNothing);
    expect(find.text('2 kelas x 7 mapel x 3 fase = 42 pertemuan'), findsOneWidget);
    expect(find.textContaining('tidak bisa dihapus'), findsOneWidget);
  });

  testWidgets('tambah kelas: id salah, ganda, dan batas empat ditolak dengan pesan', (tester) async {
    await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf())));
    await isi(tester, _kolom('Id kelas baru'), 'A_1');
    await ketuk(tester, _tambahKelas);
    expect(find.textContaining('Id kelas 1 sampai 10 huruf atau angka'), findsOneWidget);
    await isi(tester, _kolom('Id kelas baru'), 'A');
    await ketuk(tester, _tambahKelas);
    expect(find.text('Kelas A sudah ada.'), findsOneWidget);
    await isi(tester, _kolom('Id kelas baru'), 'C');
    await ketuk(tester, _tambahKelas);
    expect(find.text('Kelas C'), findsOneWidget);
    expect(find.text('3 kelas x 7 mapel x 3 fase = 63 pertemuan'), findsOneWidget);
    await isi(tester, _kolom('Id kelas baru'), 'D');
    await ketuk(tester, _tambahKelas);
    expect(find.text('Kelas D'), findsOneWidget);
    // Sudah empat: tombol dan kolom mati.
    expect(tester.widget<OutlinedButton>(_tambahKelas).onPressed, isNull);
    expect(tester.widget<TextField>(_kolom('Id kelas baru')).enabled, isFalse);
  });

  testWidgets('tambah kelas: satu huruf dibesarkan, dan yang kembar dikenali tanpa membedakan huruf besar dan kecil', (tester) async {
    await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf(timpa: {'kelas': ['A', 'ipa']}))));
    await isi(tester, _kolom('Id kelas baru'), 'a');
    await ketuk(tester, _tambahKelas);
    expect(find.text('Kelas A sudah ada.'), findsOneWidget);
    await isi(tester, _kolom('Id kelas baru'), 'IPA');
    await ketuk(tester, _tambahKelas);
    expect(find.text('Kelas ipa sudah ada.'), findsOneWidget, reason: 'pesannya menyebut nama yang tersimpan');
    expect(find.text('2 kelas x 7 mapel x 3 fase = 42 pertemuan'), findsOneWidget);
    await isi(tester, _kolom('Id kelas baru'), 'c');
    await ketuk(tester, _tambahKelas);
    expect(find.text('Kelas C'), findsOneWidget);
    await isi(tester, _kolom('Id kelas baru'), 'ips');
    await ketuk(tester, _tambahKelas);
    expect(find.text('Kelas ips'), findsOneWidget, reason: 'lebih dari satu huruf disimpan seperti diketik');
  });

  testWidgets('kolom Id kelas baru dibacakan dengan namanya saja, terpisah dari keterangan dan daftar kelas', (tester) async {
    final semantik = tester.ensureSemantics();
    await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf())));
    expect(namaKolomTerbaca(tester, _kolom('Id kelas baru')), 'Id kelas baru');
    expect(find.semantics.byLabel('Rombongan belajar, mis. A dan B. Paling banyak 4 kelas.'), findsOne);
    semantik.dispose();
  });

  testWidgets('hapus kelas memperbarui ringkasan dan menandai perubahan', (tester) async {
    await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf())));
    await ketuk(tester, find.byTooltip('Hapus kelas B'));
    expect(find.text('Kelas B'), findsNothing);
    expect(find.text('1 kelas x 7 mapel x 3 fase = 21 pertemuan'), findsOneWidget);
    expect(find.text('Belum disimpan'), findsOneWidget);
  });

  testWidgets('preset 7 mapel UTBK: langsung bila kosong, konfirmasi bila sudah ada', (tester) async {
    await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf(timpa: {'mapel': <Object?>[]}))));
    expect(find.text('Belum ada mapel.'), findsOneWidget);
    await ketuk(tester, find.text('Pakai 7 mapel UTBK'));
    expect(find.text('Mapel 7'), findsOneWidget);
    expect(tester.widget<TextField>(_kolom('Nama mapel 1')).controller!.text, Kontrak.mapelBawaan.first.nama);
    expect(tester.widget<TextField>(_kolom('Id 4')).controller!.text, 'pk');
    // Sudah terisi: ada konfirmasi; Batal tidak mengubah apa pun.
    await ketuk(tester, find.text('Pakai 7 mapel UTBK'));
    expect(find.text('Ganti dengan 7 mapel UTBK?'), findsOneWidget);
    for (final m in Kontrak.mapelBawaan) {
      expect(find.descendant(of: find.byType(AlertDialog), matching: find.textContaining(m.nama)), findsOneWidget, reason: m.nama);
    }
    await ketuk(tester, find.text('Batal'));
    expect(find.text('Ganti dengan 7 mapel UTBK?'), findsNothing);
    await ketuk(tester, find.byTooltip('Hapus mapel 7'));
    expect(find.text('Mapel 7'), findsNothing);
    await ketuk(tester, find.text('Pakai 7 mapel UTBK'));
    await ketuk(tester, find.text('Ganti'));
    expect(find.text('Mapel 7'), findsOneWidget);
  });

  testWidgets('mapel baru: id mengikuti singkatan sampai diubah tangan', (tester) async {
    await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf(timpa: {'mapel': <Object?>[]}))));
    await ketuk(tester, find.widgetWithText(OutlinedButton, 'Tambah mapel'));
    await isi(tester, _kolom('Nama mapel 1'), 'Biologi');
    expect(tester.widget<TextField>(_kolom('Id 1')).controller!.text, 'biologi');
    await isi(tester, _kolom('Singkatan 1'), 'BIO');
    expect(tester.widget<TextField>(_kolom('Id 1')).controller!.text, 'bio');
    await isi(tester, _kolom('Id 1'), 'bio2');
    await isi(tester, _kolom('Singkatan 1'), 'BIOL');
    expect(tester.widget<TextField>(_kolom('Id 1')).controller!.text, 'bio2');
  });

  testWidgets('mapel tersimpan: id terkunci dan tidak mengikuti singkatan; mapel baru dan preset yang belum disimpan bebas', (tester) async {
    const terkunci = 'Id mapel yang sudah disimpan tidak bisa diubah. Ubah nama atau singkatannya saja.';
    final r = await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf())));
    for (var i = 1; i <= 7; i++) {
      expect(_isian(tester, 'Id $i').enabled, isFalse, reason: 'Id $i');
    }
    expect(_isian(tester, 'Id 1').decoration!.helperText, 'tetap');
    expect(find.textContaining(terkunci), findsOneWidget);
    await isi(tester, _kolom('Singkatan 1'), 'PUM');
    expect(_teks(tester, 'Id 1'), 'pu');

    await ketuk(tester, _tambahMapel);
    expect(_isian(tester, 'Id 8').enabled, isTrue);
    expect(_isian(tester, 'Id 8').decoration!.helperText, 'huruf kecil');
    await isi(tester, _kolom('Nama mapel 8'), 'Biologi');
    await isi(tester, _kolom('Singkatan 8'), 'BIO');
    await ketuk(tester, _simpan);
    expect(((r.panggilan.single.perubahan['mapel'] as List).last as Map)['id'], 'bio');
    expect(_isian(tester, 'Id 8').enabled, isFalse, reason: 'sesudah disimpan ikut terkunci');
    await isi(tester, _kolom('Singkatan 8'), 'BIOL');
    expect(_teks(tester, 'Id 8'), 'bio', reason: 'id yang sudah disimpan tidak lagi mengikuti singkatan');

    // Preset di program yang mapelnya sudah tersimpan: id yang sama tetap terkunci.
    await ketuk(tester, find.text('Pakai 7 mapel UTBK'));
    await ketuk(tester, find.text('Ganti'));
    expect(_isian(tester, 'Id 4').enabled, isFalse);

    await _pasangMapelBaru(tester);
    expect(_isian(tester, 'Id 4').enabled, isTrue);
    expect(find.textContaining(terkunci), findsNothing);
  });

  testWidgets('galat mapel: id tidak sah, ganda, dan nama kosong dilaporkan dan menahan simpan', (tester) async {
    final r = await _pasangMapelBaru(tester);
    await isi(tester, _kolom('Id 1'), 'PU!');
    await isi(tester, _kolom('Id 2'), 'pu');
    await isi(tester, _kolom('Nama mapel 3'), '');
    expect(find.textContaining('Mapel 1: id 1 sampai 12 huruf kecil atau angka'), findsOneWidget);
    await isi(tester, _kolom('Id 1'), 'pu');
    expect(find.textContaining('Mapel 2: id pu dipakai dua kali.'), findsOneWidget);
    expect(find.textContaining('Mapel 3: nama wajib diisi'), findsOneWidget);
    await ketuk(tester, _simpan);
    expect(r.panggilan, isEmpty);
    expect(_galat(tester, 'Id 2'), 'Id pu dipakai dua kali.');
  });

  testWidgets('singkatan mapel dan nama fase yang kosong ditolak di layar, seperti nama mapel', (tester) async {
    final r = await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf())));
    await isi(tester, _kolom('Singkatan 2'), ' ');
    await isi(tester, _kolom('Nama fase 3'), '');
    expect(find.text('• Mapel 2: singkatan wajib diisi, paling banyak 12 karakter.'), findsOneWidget);
    expect(find.text('• Fase 3: nama wajib diisi, paling banyak 60 karakter.'), findsOneWidget);
    await ketuk(tester, _simpan);
    expect(r.panggilan, isEmpty);
    expect(_galat(tester, 'Singkatan 2'), 'Singkatan wajib diisi, paling banyak 12 karakter.');
    expect(_galat(tester, 'Nama fase 3'), 'Nama wajib diisi, paling banyak 60 karakter.');
  });

  testWidgets('Simpan ditolak: kolom yang salah ditandai dan digulir ke layar; diperbaiki berarti tandanya hilang', (tester) async {
    final r = await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf())));
    await isi(tester, _kolom('Nama mapel 5'), '');
    await isi(tester, _kolom('Singkatan 6'), '');
    expect(_galat(tester, 'Nama mapel 5'), isNull, reason: 'belum menekan Simpan');
    await ketuk(tester, _simpan);
    expect(r.panggilan, isEmpty);
    expect(find.text('Mapel 5: nama wajib diisi, paling banyak 100 karakter.'), findsOneWidget, reason: 'pesan sekejap tetap satu kalimat utuh');
    expect(_galat(tester, 'Nama mapel 5'), 'Nama wajib diisi, paling banyak 100 karakter.');
    expect(_galat(tester, 'Singkatan 6'), 'Singkatan wajib diisi, paling banyak 12 karakter.');
    expect(_galat(tester, 'Nama mapel 4'), isNull);
    final kolom = tester.getRect(_kolom('Nama mapel 5'));
    expect(kolom.top, greaterThanOrEqualTo(0), reason: 'kolom pertama yang salah terlihat');
    expect(kolom.bottom, lessThanOrEqualTo(844));

    await isi(tester, _kolom('Nama mapel 5'), 'Literasi');
    expect(_galat(tester, 'Nama mapel 5'), isNull);
    expect(_galat(tester, 'Singkatan 6'), isNotNull);
    await isi(tester, _kolom('Singkatan 6'), 'LBE');
    await ketuk(tester, _simpan);
    expect(r.panggilan, hasLength(1));
    // Sesudah tersimpan, tanda baru menunggu Simpan berikutnya lagi.
    await isi(tester, _kolom('Nama mapel 5'), '');
    expect(_galat(tester, 'Nama mapel 5'), isNull);
  });

  testWidgets('teks yang ditempel tidak dipotong: kolomnya menulis kelebihannya dan Simpan ditahan', (tester) async {
    final r = await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf())));
    for (final (label, maks) in [('Nama mapel 1', Kontrak.batasMapelNamaMaks), ('Singkatan 1', Kontrak.batasMapelSingkatanMaks), ('Nama fase 1', Kontrak.batasFaseNamaMaks)]) {
      await isi(tester, _kolom(label), 'x' * (maks + 20));
      expect(_teks(tester, label), hasLength(maks + 20), reason: label);
      expect(_galat(tester, label), 'Kelebihan 20 karakter. Paling banyak $maks.', reason: label);
    }
    await ketuk(tester, _simpan);
    expect(r.panggilan, isEmpty);
    await isi(tester, _kolom('Nama mapel 1'), ' ${'x' * Kontrak.batasMapelNamaMaks} ');
    expect(_galat(tester, 'Nama mapel 1'), isNull, reason: 'spasi di tepi tidak dihitung');

    await ketuk(tester, _tambahMapel);
    await isi(tester, _kolom('Id 8'), 'x' * 15);
    expect(_galat(tester, 'Id 8'), 'Kelebihan 3 karakter. Paling banyak 12.');

    await isi(tester, _kolom('Id kelas baru'), 'SangatPanjangSekali');
    expect(_teks(tester, 'Id kelas baru'), 'SangatPanjangSekali');
    await ketuk(tester, _tambahKelas);
    expect(find.textContaining('Id kelas 1 sampai 10 huruf atau angka'), findsOneWidget);
  });

  for (final lebar in [320.0, 390.0, 768.0, 1280.0]) {
    for (final skala in skalaTeks) {
      testWidgets('pesan merah di kolom mapel dan fase terbaca utuh pada lebar $lebar, skala teks $skala', (tester) async {
        temaUji = buatTema();
        addTearDown(() => temaUji = null);
        await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf(timpa: {'mapel': <Object?>[]}))), lebar: lebar, tinggi: 900, skala: skala);
        void utuh(String label) {
          final pesan = _galat(tester, label)!;
          final teks = find.descendant(of: _kolom(label), matching: find.text(pesan));
          expect(tester.renderObject<RenderParagraph>(find.descendant(of: teks, matching: find.byType(RichText))).didExceedMaxLines, isFalse, reason: '$label: $pesan');
        }

        await ketuk(tester, _tambahMapel);
        await isi(tester, _kolom('Nama mapel 1'), 'x' * 130);
        await isi(tester, _kolom('Singkatan 1'), 'x' * 130);
        await isi(tester, _kolom('Id 1'), 'x' * 130);
        for (final label in ['Nama mapel 1', 'Singkatan 1', 'Id 1']) {
          expect(_galat(tester, label), startsWith('Kelebihan'));
          utuh(label);
        }
        await isi(tester, _kolom('Nama mapel 1'), '');
        await isi(tester, _kolom('Singkatan 1'), '');
        await isi(tester, _kolom('Id 1'), 'PU!');
        await isi(tester, _kolom('Nama fase 1'), '');
        await ketuk(tester, _simpan);
        for (final (label, pesan) in [
          ('Nama mapel 1', 'Nama wajib diisi, paling banyak 100 karakter.'),
          ('Singkatan 1', 'Singkatan wajib diisi, paling banyak 12 karakter.'),
          ('Id 1', 'Id 1 sampai 12 huruf kecil atau angka, tanpa spasi.'),
          ('Nama fase 1', 'Nama wajib diisi, paling banyak 60 karakter.'),
        ]) {
          expect(_galat(tester, label), pesan);
          utuh(label);
        }
      });
    }
  }

  testWidgets('galat lebih dari lima: lima dulu, Lihat semua membuka sisanya', (tester) async {
    await _pasangMapelBaru(tester);
    for (var i = 1; i <= 7; i++) {
      await isi(tester, _kolom('Id $i'), 'X$i!');
    }
    final galat = find.textContaining(': id 1 sampai 12 huruf kecil atau angka');
    expect(galat, findsNWidgets(5));
    expect(find.text('Lihat semua (7)'), findsOneWidget);
    await ketuk(tester, find.byKey(const Key('galat-lihat-semua')));
    expect(galat, findsNWidgets(7));
    await ketuk(tester, find.text('Tampilkan lebih sedikit'));
    expect(galat, findsNWidgets(5));
  });

  testWidgets('layar lebar: satu baris per mapel dan per fase; ponsel bertumpuk', (tester) async {
    double atas(Finder f) => tester.getTopLeft(f).dy;
    await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf())), lebar: 1280, tinggi: 900);
    expect(atas(_kolom('Singkatan 1')), atas(_kolom('Nama mapel 1')));
    expect(atas(_kolom('Id 1')), atas(_kolom('Nama mapel 1')));
    expect(tester.getTopLeft(_kolom('Singkatan 1')).dx, greaterThan(tester.getTopRight(_kolom('Nama mapel 1')).dx));
    expect(atas(_kolom('Nama mapel 2')), lessThan(atas(_kolom('Nama mapel 1')) + 130), reason: 'satu baris per mapel');
    final mulai = find.textContaining('Mulai: 1 Maret 2027');
    expect(mulai, findsOneWidget);
    expect((atas(mulai) - atas(_kolom('Nama fase 1'))).abs(), lessThan(24));

    await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf())));
    expect(atas(_kolom('Singkatan 1')), greaterThan(atas(_kolom('Nama mapel 1'))));
    expect(atas(find.textContaining('Mulai: 1 Maret 2027')), greaterThan(atas(_kolom('Nama fase 1'))));
  });

  testWidgets('layar lebar: nama ketujuh mapel bawaan dan label kolomnya terbaca utuh', (tester) async {
    temaUji = buatTema();
    addTearDown(() => temaUji = null);
    await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf())), lebar: 1280, tinggi: 900);
    for (var i = 0; i < 3; i++) {
      await ketuk(tester, _tambahMapel);
    }
    expect(tester.getTopLeft(_kolom('Singkatan 10')).dy, tester.getTopLeft(_kolom('Nama mapel 10')).dy, reason: 'satu baris per mapel');
    for (var i = 1; i <= 7; i++) {
      final teks = tester.state<EditableTextState>(find.descendant(of: _kolom('Nama mapel $i'), matching: find.byType(EditableText))).renderEditable;
      expect(teks.maxScrollExtent, 0, reason: 'nama mapel $i terpotong');
    }
    for (final label in ['Nama mapel 10', 'Singkatan 10', 'Id 10']) {
      expect(tester.renderObject<RenderParagraph>(find.text(label)).didExceedMaxLines, isFalse, reason: label);
    }
    expect(tester.getSize(_kolom('Nama mapel 1')).width, greaterThanOrEqualTo(330));

    // Ambang: kotak mapel yang terlalu sempit untuk nama terpanjang menumpuk kolomnya; baris fase tetap sebaris.
    double kotak() => tester.getSize(find.ancestor(of: _kolom('Nama mapel 1'), matching: find.byType(LayoutBuilder)).first).width;
    await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf())), lebar: 800, tinggi: 900);
    final tepi = 800 - kotak();
    for (final (lebar, sebaris) in [(700, false), (720, true)]) {
      await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf())), lebar: lebar + tepi, tinggi: 900);
      expect(kotak(), lebar);
      expect(tester.getTopLeft(_kolom('Singkatan 1')).dy == tester.getTopLeft(_kolom('Nama mapel 1')).dy, sebaris, reason: 'kotak selebar $lebar');
      expect((tester.getTopLeft(find.textContaining('Mulai: 1 Maret 2027')).dy - tester.getTopLeft(_kolom('Nama fase 1')).dy).abs(), lessThan(24));
    }
  });

  testWidgets('hapus fase sesudah pertemuan dibuat: fase tersimpan hanya dari belakang, baris baru bebas', (tester) async {
    String belum(int n) => 'Fase $n belum bisa dihapus. Jadwal, materi, dan absen tersimpan menurut nomor fase, jadi hapus mulai dari fase terakhir.';
    final r = await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf())));
    await ketuk(tester, find.byTooltip('Hapus fase 2'));
    expect(find.text(belum(2)), findsOneWidget);
    expect([for (var n = 1; n <= 3; n++) _teks(tester, 'Nama fase $n')], ['Fase 1', 'Fase 2', 'Fase 3']);
    expect(r.perubahanBerganti, isEmpty, reason: 'tidak ada yang berubah');

    // Baris baru di belakang fase tersimpan: nomornya akan diambil alih, jadi baris baru dihapus dulu.
    await ketuk(tester, _tambahFase);
    await ketuk(tester, find.byTooltip('Hapus fase 3'));
    expect(find.text(belum(3)), findsOneWidget);
    expect(_kolom('Nama fase 4'), findsOneWidget);
    await ketuk(tester, find.byTooltip('Hapus fase 4'));
    expect(_kolom('Nama fase 4'), findsNothing);
    await ketuk(tester, find.byTooltip('Hapus fase 3'));
    await ketuk(tester, find.byTooltip('Hapus fase 2'));
    expect(_kolom('Nama fase 2'), findsNothing);
    await ketuk(tester, _simpan);
    expect(r.panggilan.single.perubahan['fase'], hasLength(1));

    // Fase yang baru saja disimpan ikut dijaga.
    await ketuk(tester, _tambahFase);
    await ketuk(tester, _tambahFase);
    await ketuk(tester, _simpan);
    await ketuk(tester, find.byTooltip('Hapus fase 2'));
    expect(find.text(belum(2)), findsOneWidget);
    expect(_kolom('Nama fase 3'), findsOneWidget);
  });

  testWidgets('fase tersimpan yang baru dihapus: fase baru menunggu penghapusannya disimpan', (tester) async {
    const tahan = 'Simpan atau kembalikan dulu fase yang dihapus, baru tambah fase baru.';
    final r = await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf())));
    await ketuk(tester, find.byTooltip('Hapus fase 3'));
    await ketuk(tester, _tambahFase);
    expect(find.text(tahan), findsOneWidget);
    expect(_kolom('Nama fase 3'), findsNothing, reason: 'baris baru akan memakai nomor 3 beserta jadwal dan materinya');

    // Server menolak (fase 3 sudah punya data): penahannya tetap berlaku.
    r.hasil = 'Fase 3 tidak bisa dihapus karena sudah punya data.';
    await ketuk(tester, _simpan);
    await ketuk(tester, _tambahFase);
    expect(_kolom('Nama fase 3'), findsNothing);

    r.hasil = null;
    await ketuk(tester, _simpan);
    expect([for (final p in r.panggilan) (p.perubahan['fase'] as List).length], [2, 2]);
    await ketuk(tester, _tambahFase);
    expect(_kolom('Nama fase 3'), findsOneWidget);
    // Baris yang belum disimpan boleh dihapus dan ditambah lagi.
    await ketuk(tester, find.byTooltip('Hapus fase 3'));
    await ketuk(tester, _tambahFase);
    expect(_kolom('Nama fase 3'), findsOneWidget);
  });

  testWidgets('fase tersimpan yang dihapus bisa dikembalikan beserta isiannya, juga sesudah server menolak penghapusannya', (tester) async {
    Finder kembalikan(int no) => find.widgetWithText(TextButton, 'Kembalikan fase $no');
    final r = await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf())));
    await isi(tester, _kolom('Nama fase 3'), 'Simulasi');
    await ketuk(tester, find.byTooltip('Hapus fase 3'));
    await ketuk(tester, find.byTooltip('Hapus fase 2'));
    expect(find.text('2 fase dihapus begitu kamu menekan Simpan.'), findsOneWidget);
    r.hasil = 'Fase 2 tidak bisa dihapus atau dipindah karena fase itu atau sesudahnya sudah punya data.';
    await ketuk(tester, _simpan);

    // Dikembalikan dari yang terakhir dihapus, jadi tiap fase kembali ke nomornya.
    await ketuk(tester, kembalikan(2));
    expect(_teks(tester, 'Nama fase 2'), 'Fase 2');
    expect(find.text('Fase 3 dihapus begitu kamu menekan Simpan.'), findsOneWidget);
    await ketuk(tester, kembalikan(3));
    expect(_teks(tester, 'Nama fase 3'), 'Simulasi');
    expect(find.textContaining('dihapus begitu'), findsNothing);
    expect(find.textContaining('Kembalikan fase'), findsNothing);
    r.hasil = null;
    await ketuk(tester, _simpan);
    expect(r.panggilan.last.perubahan['fase'], [
      for (final (i, f) in programDraf().fase.indexed) {...f.keMap(), if (i == 2) 'nama': 'Simulasi'},
    ]);
    await ketuk(tester, _tambahFase);
    expect(_kolom('Nama fase 4'), findsOneWidget);
  });

  testWidgets('Kembalikan fase tidak ada lagi sesudah penghapusannya tersimpan, dan tidak ada sebelum pertemuan dibuat', (tester) async {
    await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf())));
    await ketuk(tester, find.byTooltip('Hapus fase 3'));
    expect(find.textContaining('Kembalikan fase'), findsOneWidget);
    await ketuk(tester, _simpan);
    expect(find.textContaining('Kembalikan fase'), findsNothing);

    await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf(timpa: {'pertemuanDibuat': false}))));
    await ketuk(tester, find.byTooltip('Hapus fase 1'));
    expect(find.textContaining('Kembalikan fase'), findsNothing, reason: 'fase baru langsung bisa ditambah');
  });

  testWidgets('hapus fase tengah sebelum pertemuan dibuat: nama bawaan mengikuti nomornya, nama buatan admin tetap; nama kembar ditolak', (tester) async {
    List<String> nama() => [
      for (var n = 1; _kolom('Nama fase $n').evaluate().isNotEmpty; n++) _teks(tester, 'Nama fase $n'),
    ];
    final r = await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf(timpa: {'pertemuanDibuat': false}))));
    await ketuk(tester, find.byTooltip('Hapus fase 2'));
    expect(nama(), ['Fase 1', 'Fase 2']);
    await ketuk(tester, _tambahFase);
    expect(nama(), ['Fase 1', 'Fase 2', 'Fase 3']);
    await isi(tester, _kolom('Nama fase 2'), 'Pemantapan');
    await ketuk(tester, find.byTooltip('Hapus fase 1'));
    expect(nama(), ['Pemantapan', 'Fase 2']);

    await isi(tester, _kolom('Nama fase 2'), ' pemantapan ');
    expect(find.text('• Fase 2: nama sama dengan fase 1.'), findsOneWidget);
    await ketuk(tester, _simpan);
    expect(r.panggilan, isEmpty);
    expect(_galat(tester, 'Nama fase 2'), 'Nama sama dengan fase 1.');
    await isi(tester, _kolom('Nama fase 2'), 'Simulasi');
    await ketuk(tester, _simpan);
    expect([for (final f in r.panggilan.single.perubahan['fase'] as List) (f as Map)['nama']], ['Pemantapan', 'Simulasi']);
  });

  testWidgets('fase: tambah fase, tumpang tindih, dan batas pertemuan 100', (tester) async {
    final r = await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf())));
    await ketuk(tester, find.widgetWithText(OutlinedButton, 'Tambah fase'));
    expect(find.byTooltip('Hapus fase 4'), findsOneWidget);
    expect(tester.widget<TextField>(_kolom('Nama fase 4')).controller!.text, 'Fase 4');
    expect(find.text('2 kelas x 7 mapel x 4 fase = 56 pertemuan'), findsOneWidget);
    await ketuk(tester, _simpan);
    final fase = r.panggilan.single.perubahan['fase'] as List;
    expect(fase.last, {'no': 4, 'nama': 'Fase 4', 'mulai': '2027-04-12', 'selesai': '2027-04-18'});
    expect(fase.first, {'no': 1, 'nama': 'Fase 1', 'mulai': '2027-03-01', 'selesai': '2027-03-14'});
  });

  testWidgets('fase tumpang tindih dan struktur terlalu besar ditolak', (tester) async {
    final tumpang = programDraf(timpa: {
      'fase': [
        {'no': 1, 'nama': 'Fase 1', 'mulai': '2027-03-01', 'selesai': '2027-03-14'},
        {'no': 2, 'nama': 'Fase 2', 'mulai': '2027-03-10', 'selesai': '2027-03-28'},
        {'no': 3, 'nama': 'Fase 3', 'mulai': '2027-04-05', 'selesai': '2027-04-01'},
      ],
    });
    final r = await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(tumpang)));
    await isi(tester, _kolom('Nama fase 1'), 'Fase satu');
    expect(find.text('• Fase 2: tidak boleh tumpang tindih dengan fase sebelumnya.'), findsOneWidget);
    expect(find.text('• Fase 3: tanggal mulai harus sebelum atau sama dengan tanggal selesai.'), findsOneWidget);
    final merah = find.text('Tidak boleh tumpang tindih dengan fase sebelumnya.');
    expect(merah, findsNothing, reason: 'belum menekan Simpan');
    await ketuk(tester, _simpan);
    expect(r.panggilan, isEmpty);
    // Baris merahnya ada di fase itu, dan fasenya digulir ke layar.
    expect(find.text('Tanggal mulai harus sebelum atau sama dengan tanggal selesai.'), findsOneWidget);
    expect(tester.widget<Text>(merah).style!.color, Warna.salah);
    expect(tester.getTopLeft(merah).dy, greaterThan(tester.getTopLeft(_kolom('Nama fase 2')).dy));
    expect(tester.getTopLeft(merah).dy, lessThan(tester.getTopLeft(_kolom('Nama fase 3')).dy));
    expect(tester.getCenter(merah).dy, inInclusiveRange(0, 844));

    final besar = programDraf(timpa: {'kelas': ['A', 'B', 'C', 'D']});
    await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(besar)));
    await ketuk(tester, find.widgetWithText(OutlinedButton, 'Tambah fase'));
    await ketuk(tester, find.widgetWithText(OutlinedButton, 'Tambah fase'));
    expect(find.text('4 kelas x 7 mapel x 5 fase = 140 pertemuan'), findsOneWidget);
    expect(find.text('• Struktur terlalu besar: kelas x mapel x fase paling banyak 100 pertemuan.'), findsOneWidget);
  });

  testWidgets('tanggal fase dipilih lewat pemilih tanggal dan dikirim', (tester) async {
    final r = await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf())));
    await ketuk(tester, find.textContaining('Mulai: 1 Maret 2027'));
    expect(find.text('Mulai fase'), findsOneWidget);
    await tester.tap(find.text('5'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Mulai: 5 Maret 2027'), findsOneWidget);
    await ketuk(tester, _simpan);
    expect(((r.panggilan.single.perubahan['fase'] as List).first as Map)['mulai'], '2027-03-05');
  });

  testWidgets('pemilih tanggal fase membatasi mulai <= selesai', (tester) async {
    await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf())));
    DatePickerDialog pemilih() => tester.widget<DatePickerDialog>(find.byType(DatePickerDialog));
    Future<void> tutup() async {
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();
    }

    await ketuk(tester, find.textContaining('Selesai: 14 Maret 2027'));
    expect(pemilih().firstDate, DateTime(2027, 3, 1));
    expect(pemilih().lastDate, DateTime(2035, 12, 31));
    await tutup();

    await ketuk(tester, find.textContaining('Mulai: 1 Maret 2027'));
    expect(pemilih().firstDate, DateTime(2024));
    expect(pemilih().lastDate, DateTime(2027, 3, 14));
    await tutup();
  });

  testWidgets('pemilih tanggal fase: pasangan kosong tidak membatasi, dan tanggal di luar 2024-2035 tidak gagal', (tester) async {
    final program = programDraf(timpa: {
      'fase': [
        {'no': 1, 'nama': 'Fase 1', 'mulai': '2040-01-10', 'selesai': ''},
      ],
    });
    await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(program)));
    DatePickerDialog pemilih() => tester.widget<DatePickerDialog>(find.byType(DatePickerDialog));

    await ketuk(tester, find.textContaining('Mulai: 10 Januari 2040'));
    expect(pemilih().firstDate, DateTime(2024));
    expect(pemilih().lastDate, DateTime(2035, 12, 31));
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();

    await ketuk(tester, find.textContaining('Selesai:'));
    expect(pemilih().firstDate, DateTime(2040, 1, 10));
    expect(pemilih().lastDate, DateTime(2040, 1, 10));
    expect(tester.takeException(), isNull);
  });

  testWidgets('simpan mengirim hanya kelas, mapel, dan fase', (tester) async {
    final r = await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf())));
    await ketuk(tester, find.byTooltip('Hapus kelas B'));
    await ketuk(tester, _simpan);
    expect(r.panggilan.single.perubahan.keys.toSet(), {'kelas', 'mapel', 'fase'});
    expect(r.panggilan.single.perubahan['kelas'], ['A']);
    expect((r.panggilan.single.perubahan['mapel'] as List).first, {'id': 'pu', 'nama': 'Penalaran Umum', 'singkatan': 'PU'});
    expect(find.text('Tersimpan'), findsOneWidget);
  });

  testWidgets('Buat pertemuan: mati selama ada perubahan, lalu menampilkan hasil dan peringatan', (tester) async {
    final fungsi = FakeFungsiBimbel()
      ..atur(Kontrak.callableKelolaProgram, {'dibuat': 42, 'ada': 0, 'peringatan': ['Kelas C tidak punya pertemuan.']}, aksi: Kontrak.aksiKelolaProgramBuatPertemuan);
    await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf(timpa: {'pertemuanDibuat': false}))), fungsi: fungsi);
    final tombol = find.widgetWithText(FilledButton, 'Buat pertemuan');
    expect(tester.widget<FilledButton>(tombol).onPressed, isNotNull);
    await ketuk(tester, find.byTooltip('Hapus kelas B'));
    expect(tester.widget<FilledButton>(tombol).onPressed, isNull);
    expect(find.text('Simpan struktur dulu sebelum membuat pertemuan.'), findsOneWidget);
    await ketuk(tester, _simpan);
    await ketuk(tester, tombol);
    final panggilan = fungsi.panggilanUntuk(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramBuatPertemuan);
    expect(panggilan, hasLength(1));
    expect(panggilan.single.data['programId'], idProgramContoh);
    expect(find.textContaining('42 pertemuan dibuat, 0 sudah ada.'), findsOneWidget);
    expect(find.textContaining('Kelas C tidak punya pertemuan.'), findsOneWidget);
  });

  testWidgets('hasil Selaraskan: menyebut yang dihapus, bernada peringatan bila ada catatan, dan hilang sesudah struktur disimpan lagi', (tester) async {
    Future<void> selaras(Map<String, Object?> keluaran) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaProgram, keluaran, aksi: Kontrak.aksiKelolaProgramBuatPertemuan);
      await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf())), fungsi: fungsi);
      await ketuk(tester, find.widgetWithText(FilledButton, 'Selaraskan pertemuan'));
    }

    Spanduk hasil() => tester.widget<Spanduk>(find.byType(Spanduk));
    await selaras({'dibuat': 0, 'ada': 42, 'dihapus': 6, 'peringatan': <Object?>[]});
    expect(hasil().pesan, '0 pertemuan dibuat, 42 sudah ada, 6 dihapus.');
    expect(hasil().nada, Nada.sukses);
    // Hasil lama tidak tampil di samping struktur yang baru disimpan.
    await isi(tester, _kolom('Nama mapel 1'), 'Penalaran');
    await ketuk(tester, _simpan);
    expect(find.byType(Spanduk), findsNothing);

    await selaras({'dibuat': 0, 'ada': 42, 'dihapus': 0, 'peringatan': ['Kelas B tidak bisa dihapus karena sudah punya data.', 'Slot A_pu tidak bisa dihapus karena masih punya tentor atau fasilitator.']});
    expect(hasil().pesan, '0 pertemuan dibuat, 42 sudah ada.\nKelas B tidak bisa dihapus karena sudah punya data.\nPU kelas A tidak bisa dihapus karena masih punya tentor atau fasilitator.');
    expect(hasil().nada, Nada.peringatan);
  });

  testWidgets('Buat pertemuan gagal: pesan galat Indonesia tampil', (tester) async {
    final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableKelolaProgram, const GalatBimbel(kode: 'failed-precondition', pesan: 'Tindakan ini belum bisa dilakukan saat ini.'));
    await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf())), fungsi: fungsi);
    await ketuk(tester, find.widgetWithText(FilledButton, 'Selaraskan pertemuan'));
    expect(find.text('Tindakan ini belum bisa dilakukan saat ini.'), findsOneWidget);
    expect(find.textContaining('pertemuan dibuat'), findsNothing);
  });

  testWidgets('hanya-baca: semua isian dan tombol nonaktif', (tester) async {
    await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programUbah(nama: 'tampilNama lengkap dan rekaman diturunkan'), bacaSaja: true)));
    expect(tester.widget<TextField>(_kolom('Nama mapel 1')).enabled, isFalse);
    expect(find.byTooltip('Hapus kelas A'), findsNothing);
    expect(_simpan, findsNothing);
    expect(tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Tambah fase')).onPressed, isNull);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Selaraskan pertemuan')).onPressed, isNull);
  });

  for (final (lebar, tinggi) in ukuranLayar) {
    for (final skala in skalaTeks) {
      testWidgets('tanpa overflow pada $lebar x $tinggi, skala teks $skala', (tester) async {
        await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf())), lebar: lebar, tinggi: tinggi, skala: skala);
        await ketuk(tester, _tambahFase);
        await ketuk(tester, _tambahMapel);
        await isi(tester, _kolom('Id 8'), 'PU!');
        await isi(tester, _kolom('Nama fase 2'), 'Fase 1');
        // Simpan ditolak, jadi pesan di bawah kolom ikut terukur.
        await ketuk(tester, _simpan);
        await gulirKeAwal(tester);
        // Telusuri kelas, kedelapan mapel dan keempat fase (satu baru ditambah), ringkasan galat, dan bagian Pertemuan di paling bawah.
        final h = await telusuriSemua(tester);
        expect(h.teks, containsAll([
          'Kelas A',
          'Kelas B',
          'Mata pelajaran',
          'Mapel 1',
          'Mapel 8',
          'Fase 1',
          'Fase 4',
          '2 kelas x 8 mapel x 4 fase = 64 pertemuan',
          'Nama wajib diisi, paling banyak 100 karakter.',
          'Id 1 sampai 12 huruf kecil atau angka, tanpa spasi.',
          'Nama sama dengan fase 1.',
          '• Mapel 8: id 1 sampai 12 huruf kecil atau angka, tanpa spasi.',
          'Belum disimpan',
          'Selaraskan pertemuan',
          'Simpan struktur dulu sebelum membuat pertemuan.',
        ]));
      });
    }
  }
}
