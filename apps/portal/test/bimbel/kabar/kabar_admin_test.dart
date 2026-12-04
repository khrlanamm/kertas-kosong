import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_kabar.dart';
import 'package:portal/halaman/bimbel/admin/langkah_kabar.dart';
import 'package:portal/halaman/bimbel/admin/pemantauan/penyedia.dart' show pembuatIdKabarProvider;

import '../admin/bantu_langkah.dart' show isi, ketuk;
import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import '../bersama/bantu_bersama.dart' show aturLayar, siapkanLokal;
import 'bantu_kabar.dart';

// Langkah Kabar editor program: kabar baru tersimpan sebagai draf, Terbitkan menyimpan dulu, batas pembangun formulir, dan
// kunci perubahan pada formulir yang sudah dijawab.

const _snbp = 'formulir SNBP terbit untuk peserta kelas A dan B, pertanyaan bersyarat dan berkas';

Kabar _kabarFixture(String nama) {
  final k = kasusSah('kabar').firstWhere((x) => x.nama == nama);
  return Kabar.dariMap(k.id, k.data, programId: idProgramContoh);
}

Future<FakeFungsiBimbel> _pasang(WidgetTester tester, {List<Kabar> kabar = const [], FakeFungsiBimbel? fungsi}) async {
  aturLayar(tester, 1280, 1000);
  final repo = FakeRepoBimbel()
    ..isiProgram(idProgramContoh, programContoh())
    ..isiKabarProgramAdmin(idProgramContoh, kabar);
  addTearDown(repo.tutup);
  final f = fungsi ?? FakeFungsiBimbel();
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      retry: (_, _) => null,
      overrides: [
        ...overrideBimbel(repo: repo, fungsi: f, uid: uidAdminContoh, sekarang: sekarangKabar),
        pembuatIdKabarProvider.overrideWithValue(() => 'kab-uji'),
      ],
      child: MaterialApp(home: Scaffold(body: LangkahKabar(program: programContoh()))),
    ),
  );
  await tester.pumpAndSettle();
  return f;
}

/// Tombol (ButtonStyleButton apa pun, termasuk varian `.icon`) yang memuat teks [teks].
Finder _tombol(String teks) => find.ancestor(of: find.text(teks), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)).first;

bool _aktif(WidgetTester tester, String teks) => tester.widget<ButtonStyleButton>(_tombol(teks)).enabled;

void main() {
  setUpAll(siapkanLokal);

  testWidgets('daftar kosong, lalu kabar baru tersimpan sebagai info draf mulai sekarang dengan sasaran semua', (tester) async {
    final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaKabar, {'dibuat': true}, aksi: Kontrak.aksiKelolaKabarSimpan);
    await _pasang(tester, fungsi: fungsi);
    expect(find.text('Belum ada kabar'), findsOneWidget);
    await ketuk(tester, find.text('Buat kabar'));
    await isi(tester, find.widgetWithText(TextField, 'Judul'), '  Libur nasional  ');
    await ketuk(tester, find.text('Simpan'));
    final p = fungsi.panggilanUntuk(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarSimpan).single;
    expect(p.data['programId'], idProgramContoh);
    expect(p.data['id'], 'kab-uji');
    expect(p.data['judul'], 'Libur nasional');
    expect(p.data['jenis'], 'info');
    expect(p.data['popup'], isFalse);
    expect(p.data['mulaiMs'], sekarangKabar.millisecondsSinceEpoch);
    expect(p.data['sampaiMs'], isNull);
    expect(p.data['sasaran'], {'peran': <String>[], 'kelas': <String>[]});
    expect(p.data['formulir'], isNull);
  });

  testWidgets('judul terlalu pendek tidak dikirim', (tester) async {
    final fungsi = await _pasang(tester);
    await ketuk(tester, find.text('Buat kabar'));
    await isi(tester, find.widgetWithText(TextField, 'Judul'), 'ab');
    await ketuk(tester, find.text('Simpan'));
    expect(find.textContaining('Judul kabar minimal 3 karakter.'), findsOneWidget);
    expect(fungsi.panggilan, isEmpty);
  });

  testWidgets('Terbitkan meminta konfirmasi, menyimpan perubahan dulu, lalu menerbitkan', (tester) async {
    final fungsi = FakeFungsiBimbel()
      ..atur(Kontrak.callableKelolaKabar, {'dibuat': true}, aksi: Kontrak.aksiKelolaKabarSimpan)
      ..atur(Kontrak.callableKelolaKabar, {'status': 'terbit'}, aksi: Kontrak.aksiKelolaKabarTerbit);
    await _pasang(tester, fungsi: fungsi);
    await ketuk(tester, find.text('Buat kabar'));
    await isi(tester, find.widgetWithText(TextField, 'Judul'), 'Libur nasional');
    await ketuk(tester, find.text('Terbitkan'));
    expect(find.text('Terbitkan kabar?'), findsOneWidget);
    await ketuk(tester, find.descendant(of: find.byType(AlertDialog), matching: find.text('Batal')));
    expect(fungsi.panggilan, isEmpty);
    await ketuk(tester, find.text('Terbitkan'));
    await ketuk(tester, find.descendant(of: find.byType(AlertDialog), matching: find.text('Terbitkan')));
    expect(fungsi.kunciPanggilan, ['${Kontrak.callableKelolaKabar}.simpan', '${Kontrak.callableKelolaKabar}.terbit']);
  });

  testWidgets('pembangun formulir: paling banyak 2 unggah berkas dan 20 pertanyaan', (tester) async {
    await _pasang(tester);
    await ketuk(tester, find.text('Buat kabar'));
    await ketuk(tester, find.text('Formulir'));
    expect(find.text('Belum ada pertanyaan. Tambahkan minimal satu.'), findsOneWidget);
    await ketuk(tester, find.text('Tambah unggah berkas'));
    await ketuk(tester, find.text('Tambah unggah berkas'));
    expect(_aktif(tester, 'Tambah unggah berkas'), isFalse);
    expect(_aktif(tester, 'Tambah teks'), isTrue);
    for (var i = 0; i < 18; i++) {
      await ketuk(tester, find.text('Tambah teks'));
    }
    expect(find.text('20 dari 20 pertanyaan · 2 dari 2 unggah berkas'), findsOneWidget);
    expect(_aktif(tester, 'Tambah teks'), isFalse);
    expect(_aktif(tester, 'Tambah pilihan'), isFalse);
  });

  testWidgets('pertanyaan pilihan baru memakai Ya/Tidak; syarat tampil hanya merujuk pilihan sebelumnya', (tester) async {
    await _pasang(tester);
    await ketuk(tester, find.text('Buat kabar'));
    await ketuk(tester, find.text('Formulir'));
    await ketuk(tester, find.text('Tambah pilihan'));
    expect(find.widgetWithText(TextField, 'Opsi 1'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Opsi 2'), findsOneWidget);
    expect(find.text('Ya'), findsOneWidget);
    expect(find.text('Tidak'), findsOneWidget);
    // Pertanyaan pertama tidak punya rujukan; pertanyaan kedua bisa merujuk yang pertama.
    expect(find.text('Tampilkan pertanyaan ini'), findsNothing);
    await ketuk(tester, find.text('Tambah teks'));
    expect(find.text('Tampilkan pertanyaan ini'), findsOneWidget);
  });

  testWidgets('formulir yang sudah dijawab: penjelasan kunci, Hapus mati, jenis dan pertanyaan lama terkunci', (tester) async {
    final snbp = _kabarFixture(_snbp);
    await _pasang(tester, kabar: [snbp]);
    expect(find.textContaining('12 jawaban'), findsOneWidget);
    await ketuk(tester, find.text(snbp.judul));
    expect(find.textContaining('Formulir ini sudah dijawab.'), findsOneWidget);
    expect(_aktif(tester, 'Hapus'), isFalse);
    expect(_aktif(tester, 'Tarik'), isTrue);
    expect(tester.widget<SegmentedButton<JenisKabar>>(find.byType(SegmentedButton<JenisKabar>)).onSelectionChanged, isNull);
    final hapusPertanyaan = find.ancestor(of: find.byTooltip('Hapus pertanyaan'), matching: find.byType(IconButton));
    expect(hapusPertanyaan, findsNWidgets(snbp.formulir!.pertanyaan.length));
    for (final e in hapusPertanyaan.evaluate()) {
      expect((e.widget as IconButton).onPressed, isNull);
    }
    // Pertanyaan baru boleh ditambahkan di akhir, tetapi tidak wajib.
    await ketuk(tester, find.text('Tambah teks'));
    expect(find.text('Pertanyaan baru pada formulir yang sudah dijawab tidak boleh wajib.'), findsOneWidget);
    expect(find.textContaining('Lihat hasil'), findsOneWidget);
  });
}
