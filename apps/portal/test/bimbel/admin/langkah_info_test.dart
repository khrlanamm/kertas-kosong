import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/halaman/bimbel/admin/langkah_info.dart';
import 'package:portal/tema.dart' show buatTema;
import 'package:portal/util/bimbel/jadwal_grid.dart' show awalHariWib;
import 'package:portal/util/waktu.dart';
import 'package:portal/widget/konten.dart';

import 'bantu_langkah.dart';
import '../bantu/bantu_telusur.dart';
import '../bantu/fixture_bimbel.dart' show muatFontPortal, temaUji;

Finder _kolom(String label) => find.widgetWithText(TextField, label);
Finder get _simpan => find.widgetWithText(FilledButton, 'Simpan');

void main() {
  setUpAll(() async {
    await siapkanLokal();
    await muatFontPortal();
  });

  testWidgets('bimbel: menampilkan isian, nama tampil, dan batas berakhir', (tester) async {
    await pasangLangkah(tester, (r) => LangkahInfo(konteks: r.konteks(programDraf())));
    expect(tester.widget<TextField>(_kolom('Judul')).controller!.text, 'Bimbel UTBK Angkatan Contoh');
    expect(find.textContaining('Deskripsi dan syarat'), findsOneWidget);
    expect(find.text('Singkat (Siti A.)'), findsOneWidget);
    expect(find.text('Lengkap'), findsOneWidget);
    expect(find.textContaining('Paling cepat 25 April 2027'), findsOneWidget);
    expect(find.textContaining('Berakhir: 26 April 2027'), findsOneWidget);
    expect(_kolom('Waktu acara'), findsNothing);
  });

  testWidgets('program uji ditandai', (tester) async {
    await pasangLangkah(tester, (r) => LangkahInfo(konteks: r.konteks(programUbah())));
    expect(find.textContaining('Ini program uji coba'), findsOneWidget);
  });

  testWidgets('simpan mengirim kunci Info saja untuk bimbel', (tester) async {
    final r = await pasangLangkah(tester, (r) => LangkahInfo(konteks: r.konteks(programDraf())));
    expect(tester.widget<FilledButton>(_simpan).onPressed, isNull);
    await isi(tester, _kolom('Judul'), '  Bimbel Baru  ');
    await isi(tester, _kolom('Deskripsi dan syarat'), '**Syarat** kelas 12');
    await ketuk(tester, find.text('Lengkap'));
    await ketuk(tester, _simpan);
    expect(r.panggilan, hasLength(1));
    final p = r.panggilan.single.perubahan;
    expect(p.keys.toSet(), {'judul', 'deskripsi', 'tampilNama', 'berakhir', 'konsultasi'});
    expect(p['konsultasi'], false);
    expect(p['judul'], 'Bimbel Baru');
    expect(p['deskripsi'], '**Syarat** kelas 12');
    expect(p['tampilNama'], 'lengkap');
    expect(p['berakhir'], programDraf().berakhir!.millisecondsSinceEpoch);
    expect(find.text('Tersimpan'), findsOneWidget);
    expect(r.perubahanBerganti, [true, false]);
  });

  testWidgets('bimbel: Konsultasi Jurusan dicentang menandai perubahan lalu ikut disimpan', (tester) async {
    final r = await pasangLangkah(tester, (r) => LangkahInfo(konteks: r.konteks(programDraf())));
    expect(find.text('Fitur tambahan'), findsOneWidget);
    expect(find.text('Isi daftar alumni di menu Alumni.'), findsOneWidget);
    final kotak = find.widgetWithText(CheckboxListTile, 'Aktifkan Konsultasi Jurusan');
    expect(tester.widget<CheckboxListTile>(kotak).value, isFalse);
    expect(tester.widget<FilledButton>(_simpan).onPressed, isNull);
    await ketuk(tester, kotak);
    expect(tester.widget<CheckboxListTile>(kotak).value, isTrue);
    expect(r.perubahanBerganti, [true]);
    await ketuk(tester, _simpan);
    expect(r.panggilan.single.perubahan['konsultasi'], true);
    expect(r.perubahanBerganti, [true, false]);
  });

  testWidgets('bimbel: Konsultasi Jurusan yang sudah aktif tercentang dan bisa dimatikan', (tester) async {
    final r = await pasangLangkah(tester, (r) => LangkahInfo(konteks: r.konteks(programDraf(timpa: {'konsultasi': true}))));
    final kotak = find.widgetWithText(CheckboxListTile, 'Aktifkan Konsultasi Jurusan');
    expect(tester.widget<CheckboxListTile>(kotak).value, isTrue);
    await ketuk(tester, kotak);
    await ketuk(tester, _simpan);
    expect(r.panggilan.single.perubahan['konsultasi'], false);
  });

  testWidgets('mengubah nama tampil memunculkan catatan hitung ulang peringkat', (tester) async {
    await pasangLangkah(tester, (r) => LangkahInfo(konteks: r.konteks(programDraf())));
    expect(find.textContaining('perlu hitung ulang peringkat'), findsNothing);
    await ketuk(tester, find.text('Lengkap'));
    expect(find.textContaining('perlu hitung ulang peringkat'), findsOneWidget);
    await ketuk(tester, find.text('Singkat (Siti A.)'));
    expect(find.textContaining('perlu hitung ulang peringkat'), findsNothing);
  });

  testWidgets('judul kosong ditolak tanpa memanggil simpan', (tester) async {
    final r = await pasangLangkah(tester, (r) => LangkahInfo(konteks: r.konteks(programDraf())));
    await isi(tester, _kolom('Judul'), '   ');
    expect(find.text('Judul wajib diisi.'), findsWidgets);
    await ketuk(tester, _simpan);
    expect(r.panggilan, isEmpty);
  });

  testWidgets('judul kosong: Simpan dari dasar halaman membawa kolom Judul ke layar dan memberinya fokus', (tester) async {
    final r = await pasangLangkah(tester, (r) => LangkahInfo(konteks: r.konteks(programDraf())));
    final fokusJudul = tester.widget<EditableText>(find.descendant(of: _kolom('Judul'), matching: find.byType(EditableText))).focusNode;
    await isi(tester, _kolom('Judul'), '');
    fokusJudul.unfocus();
    await tester.ensureVisible(_simpan);
    await tester.pumpAndSettle();
    expect(_kolom('Judul').hitTestable(), findsNothing, reason: 'kolomnya di luar layar sebelum Simpan ditekan');
    await tester.tap(_simpan);
    await tester.pumpAndSettle();
    expect(r.panggilan, isEmpty);
    expect(find.descendant(of: find.byType(SnackBar), matching: find.text('Judul wajib diisi.')), findsOneWidget);
    expect(_kolom('Judul').hitTestable(), findsOneWidget);
    expect(fokusJudul.hasPrimaryFocus, isTrue);
  });

  testWidgets('tanggal berakhir terlalu awal: Simpan membawa kartu Program berakhir ke layar', (tester) async {
    final program = programDraf(timpa: {'berakhir': ts(DateTime.utc(2027, 3, 1))});
    // Layar pendek, supaya kartunya di luar layar saat tombol Simpan terlihat.
    final r = await pasangLangkah(tester, (r) => LangkahInfo(konteks: r.konteks(program)), tinggi: 480);
    await isi(tester, _kolom('Judul'), 'Judul lain');
    await tester.ensureVisible(_simpan);
    await tester.pumpAndSettle();
    expect(find.text('Program berakhir').hitTestable(), findsNothing, reason: 'kartunya di luar layar sebelum Simpan ditekan');
    await tester.tap(_simpan);
    await tester.pumpAndSettle();
    expect(r.panggilan, isEmpty);
    expect(find.text('Program berakhir').hitTestable(), findsOneWidget);
  });

  testWidgets('berakhir sebelum batas minimal ditolak; Pakai bawaan memulihkannya', (tester) async {
    final program = programDraf(timpa: {'berakhir': ts(DateTime.utc(2027, 3, 1))});
    final r = await pasangLangkah(tester, (r) => LangkahInfo(konteks: r.konteks(program)));
    expect(find.text('• Tanggal berakhir harus minimal 25 April 2027.'), findsOneWidget);
    await isi(tester, _kolom('Judul'), 'Judul lain');
    await ketuk(tester, _simpan);
    expect(r.panggilan, isEmpty);
    await ketuk(tester, find.text('Pakai bawaan'));
    expect(find.text('• Tanggal berakhir harus minimal 25 April 2027.'), findsNothing);
    await ketuk(tester, _simpan);
    expect(r.panggilan.single.perubahan['berakhir'], program.fase.last.akhir!.add(const Duration(days: 14)).millisecondsSinceEpoch);
  });

  testWidgets('di desktop judul pemilih tanggalnya terbaca utuh', (tester) async {
    await pasangLangkah(tester, (r) => LangkahInfo(konteks: r.konteks(programDraf())), lebar: 1440, tinggi: 900);
    await ketuk(tester, find.textContaining('Berakhir: 26 April 2027'));
    final judul = find.descendant(of: find.byType(DatePickerDialog), matching: find.text('Berakhir'));
    expect(judul, findsOneWidget);
    // Kepala pemilih tanggal mendatar hanya selebar 152 piksel, satu baris.
    expect(tester.renderObject<RenderParagraph>(find.descendant(of: judul, matching: find.byType(RichText))).didExceedMaxLines, isFalse);
  });

  testWidgets('berakhir kosong memakai bawaan terhitung', (tester) async {
    final program = programDraf(timpa: {'berakhir': null});
    expect(program.berakhir, isNull);
    await pasangLangkah(tester, (r) => LangkahInfo(konteks: r.konteks(program)));
    expect(find.textContaining('Berakhir: 25 April 2027'), findsOneWidget);
    expect(formatTanggal(awalHariWib('2027-04-25')), '25 April 2027');
  });

  for (final (lebar, skala) in const [(320.0, 1.0), (320.0, 2.0), (390.0, 1.0)]) {
    testWidgets('cara menulis di bawah kolom deskripsi terbaca utuh pada lebar $lebar, skala $skala', (tester) async {
      temaUji = buatTema();
      addTearDown(() => temaUji = null);
      await pasangLangkah(tester, lebar: lebar, tinggi: 844, skala: skala, (r) => LangkahInfo(konteks: r.konteks(programDraf())));
      expect(paragraf(tester, find.text(bantuanMarkdown)).didExceedMaxLines, isFalse);
    });
  }

  testWidgets('pratinjau Markdown memakai widget Konten', (tester) async {
    await pasangLangkah(tester, (r) => LangkahInfo(konteks: r.konteks(programDraf())));
    expect(find.byType(Konten), findsNothing);
    await ketuk(tester, find.text('Pratinjau'));
    expect(find.byType(Konten), findsOneWidget);
    await ketuk(tester, find.text('Tulis'));
    expect(find.byType(Konten), findsNothing);
  });

  testWidgets('seminar: waktu acara dan tempat tampil dan dikirim; tanpa nama tampil dan berakhir', (tester) async {
    final r = await pasangLangkah(tester, (r) => LangkahInfo(konteks: r.konteks(programSeminar())));
    expect(_kolom('Waktu acara'), findsOneWidget);
    expect(_kolom('Tempat'), findsOneWidget);
    expect(find.text('Nama di papan peringkat'), findsNothing);
    expect(find.text('Program berakhir'), findsNothing);
    // Konsultasi Jurusan juga untuk seminar (A-179), dengan keterangan untuk peserta seminar.
    expect(find.text('Fitur tambahan'), findsOneWidget);
    expect(find.textContaining('Peserta seminar yang diterima'), findsOneWidget);
    await isi(tester, _kolom('Waktu acara'), 'Sabtu, 23 Januari 2027');
    await isi(tester, _kolom('Tempat'), 'Aula SMAN 1');
    await ketuk(tester, find.widgetWithText(CheckboxListTile, 'Aktifkan Konsultasi Jurusan'));
    await ketuk(tester, _simpan);
    expect(r.panggilan.single.perubahan.keys.toSet(), {'judul', 'deskripsi', 'waktuAcara', 'tempat', 'konsultasi'});
    expect(r.panggilan.single.perubahan['waktuAcara'], 'Sabtu, 23 Januari 2027');
    expect(r.panggilan.single.perubahan['konsultasi'], isTrue);
  });

  testWidgets('simpan gagal: tetap belum disimpan', (tester) async {
    final r = PerekamSimpan()..hasil = 'Data sudah diubah orang lain. Muat ulang.';
    await pasangLangkah(tester, (r) => LangkahInfo(konteks: r.konteks(programDraf())), perekam: r);
    await isi(tester, _kolom('Judul'), 'Judul lain');
    await ketuk(tester, _simpan);
    expect(find.text('Belum disimpan'), findsOneWidget);
  });

  testWidgets('hanya-baca: semua isian nonaktif dan tanpa tombol Simpan', (tester) async {
    await pasangLangkah(tester, (r) => LangkahInfo(konteks: r.konteks(programUbah(timpa: {'status': 'dihapus'}), bacaSaja: true)));
    expect(tester.widget<TextField>(_kolom('Judul')).enabled, isFalse);
    expect(_simpan, findsNothing);
    expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Pakai bawaan')).onPressed, isNull);
    expect(tester.widget<CheckboxListTile>(find.widgetWithText(CheckboxListTile, 'Aktifkan Konsultasi Jurusan')).onChanged, isNull);
  });

  group('program selesai: hanya Konsultasi Jurusan yang masih bisa diubah (A-210)', () {
    final kotak = find.widgetWithText(CheckboxListTile, 'Aktifkan Konsultasi Jurusan');
    final tanya = find.text('Tutup Konsultasi Jurusan?');
    bool tercentang(WidgetTester tester) => tester.widget<CheckboxListTile>(kotak).value!;

    Future<PerekamSimpan> buka(WidgetTester tester, {required bool konsultasi, bool seminar = false, String? galat}) => pasangLangkah(
      tester,
      (r) => LangkahInfo(
        konteks: r.konteks(
          programUbah(nama: seminar ? 'seminar lama dengan kuota besar' : null, timpa: {'status': 'selesai', 'konsultasi': konsultasi}),
          bacaSaja: true,
        ),
      ),
      perekam: PerekamSimpan()..hasil = galat,
    );

    for (final (jenis, seminar, siapa) in [('bimbel', false, 'Anggota'), ('seminar', true, 'Peserta')]) {
      testWidgets('$jenis: mematikannya bertanya dulu, lalu langsung tersimpan tanpa isian lain', (tester) async {
        final r = await buka(tester, konsultasi: true, seminar: seminar);
        expect(tester.widget<TextField>(_kolom('Judul')).enabled, isFalse);
        expect(tester.widget<TextField>(_kolom('Deskripsi dan syarat')).enabled, isFalse);
        expect(_simpan, findsNothing);

        await ketuk(tester, kotak);
        expect(tanya, findsOneWidget);
        expect(find.text('$siapa program ini langsung tidak bisa membuka Konsultasi Jurusan lagi.'), findsOneWidget);
        await ketuk(tester, find.text('Batal'));
        expect(r.panggilan, isEmpty);
        expect(tercentang(tester), isTrue);

        await ketuk(tester, kotak);
        await ketuk(tester, find.widgetWithText(FilledButton, 'Tutup konsultasi'));
        expect(r.panggilan.single.perubahan, {'konsultasi': false});
        expect(tercentang(tester), isFalse);
        expect(r.perubahanBerganti, isEmpty, reason: 'tidak ada perubahan yang menunggu tombol Simpan');
      });
    }

    testWidgets('menyalakannya lagi langsung tersimpan tanpa pertanyaan', (tester) async {
      final r = await buka(tester, konsultasi: false);
      await ketuk(tester, kotak);
      expect(tanya, findsNothing);
      expect(r.panggilan.single.perubahan, {'konsultasi': true});
      expect(tercentang(tester), isTrue);
    });

    testWidgets('gagal menyimpan: centangnya kembali seperti semula dan bisa dicoba lagi', (tester) async {
      final r = await buka(tester, konsultasi: true, galat: 'Server tidak dapat dihubungi. Periksa koneksi lalu coba lagi.');
      await ketuk(tester, kotak);
      await ketuk(tester, find.widgetWithText(FilledButton, 'Tutup konsultasi'));
      expect(r.panggilan, hasLength(1));
      expect(tercentang(tester), isTrue);
      expect(tester.widget<CheckboxListTile>(kotak).onChanged, isNotNull);
    });
  });

  testWidgets('teks yang lolos batas ketikan tetapi melewati batas server ditandai kelebihannya (A-210)', (tester) async {
    await pasangLangkah(tester, (r) => LangkahInfo(konteks: r.konteks(programDraf())));
    final kelebihan = find.textContaining('Kelebihan');
    // Kolomnya menghitung satu emoji satu karakter, server dua: 4.997 huruf dan 3 emoji = 5.000 karakter di layar, 5.003 di server.
    await isi(tester, _kolom('Deskripsi dan syarat'), '${'a' * 4997}\u{1F600}\u{1F600}\u{1F600}');
    expect(find.text('Kelebihan 3 karakter. Satu emoji bisa dihitung dua atau lebih.'), findsOneWidget);
    await isi(tester, _kolom('Deskripsi dan syarat'), '${'a' * 4994}\u{1F600}\u{1F600}\u{1F600}');
    expect(kelebihan, findsNothing);
  });

  for (final (lebar, tinggi) in ukuranLayar) {
    for (final skala in skalaTeks) {
      testWidgets('tanpa overflow pada $lebar x $tinggi, skala teks $skala (bimbel dan seminar)', (tester) async {
        await pasangLangkah(tester, (r) => LangkahInfo(konteks: r.konteks(programUbah())), lebar: lebar, tinggi: tinggi, skala: skala);
        await isi(tester, _kolom('Judul'), '');
        // Telusuri seluruh formulir bertahap; isi kunci dari atas sampai tombol Simpan harus tampil.
        final h = await telusuriSemua(tester);
        expect(
          h.teks,
          containsAll([
            'Judul dan deskripsi',
            'Judul wajib diisi.',
            'Deskripsi dan syarat',
            'Nama di papan peringkat',
            'Program berakhir',
            'Pakai bawaan',
            'Fitur tambahan',
            'Aktifkan Konsultasi Jurusan',
            'Isi daftar alumni di menu Alumni.',
            'Simpan',
            'Belum disimpan',
          ]),
        );
        await pasangLangkah(tester, (r) => LangkahInfo(konteks: r.konteks(programSeminar())), lebar: lebar, tinggi: tinggi, skala: skala);
        final s = await telusuriSemua(tester);
        expect(s.teks, containsAll(['Judul dan deskripsi', 'Acara', 'Waktu acara', 'Tempat', 'Simpan', 'Tersimpan']));
        expect(s.ada('Nama di papan peringkat'), isFalse, reason: 'seminar tidak punya papan peringkat');
      });
    }
  }
}
