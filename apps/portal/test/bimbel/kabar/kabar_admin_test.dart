import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_kabar.dart';
import 'package:portal/data/bimbel/model_program.dart' show ProgramBimbel;
import 'package:portal/halaman/bimbel/admin/halaman_kabar_admin.dart';
import 'package:portal/halaman/bimbel/admin/kabar/susunan_kabar.dart' show opsiSkala5, opsiYaMungkinTidak;
import 'package:portal/halaman/bimbel/admin/langkah_kabar.dart';
import 'package:portal/halaman/bimbel/admin/pemantauan/penyedia.dart' show pembuatIdKabarProvider;
import 'package:portal/halaman/bimbel/admin/widget_program.dart' show SaluranBerubah;
import 'package:portal/util/bimbel/suntingan_belum_disimpan.dart';
import 'package:portal/widget/kepala_halaman.dart';

import '../admin/bantu_langkah.dart' show isi, ketuk, programUbah;
import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import '../bersama/bantu_bersama.dart' show aturLayar, siapkanLokal;
import 'bantu_kabar.dart';

// Langkah Kabar editor program: kabar baru tersimpan sebagai draf, Terbitkan menyimpan dulu, batas pembangun formulir, kunci
// perubahan pada formulir yang sudah dijawab, templat survei, Skala 1-5, syarat sertifikat, dan ringkasan hasil.

const _snbp = 'formulir SNBP terbit untuk peserta kelas A dan B, pertanyaan bersyarat dan berkas';

Kabar _kabarFixture(String nama) {
  final k = kasusSah('kabar').firstWhere((x) => x.nama == nama);
  return Kabar.dariMap(k.id, k.data, programId: idProgramContoh);
}

/// [lapor]: pasang di dalam [SaluranBerubah] seperti di editor program, dan catat laporannya.
Future<FakeFungsiBimbel> _pasang(WidgetTester tester, {List<Kabar> kabar = const [], FakeFungsiBimbel? fungsi, ProgramBimbel? program, List<bool>? lapor}) async {
  aturLayar(tester, 1280, 1000);
  final p = program ?? programContoh();
  final repo = FakeRepoBimbel()
    ..isiProgram(idProgramContoh, p)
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
      child: MaterialApp(
        home: Scaffold(body: lapor == null ? LangkahKabar(program: p) : SaluranBerubah(padaBerubah: lapor.add, child: LangkahKabar(program: p))),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return f;
}

/// Tombol (ButtonStyleButton apa pun, termasuk varian `.icon`) yang memuat teks [teks].
Finder _tombol(String teks) => find.ancestor(of: find.text(teks), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)).first;

bool _aktif(WidgetTester tester, String teks) => tester.widget<ButtonStyleButton>(_tombol(teks)).enabled;

const _sertifikat = 'Wajib diisi sebelum sertifikat dibuka';

/// Tutup pesan bawah ("Templat dipakai...") yang menutupi tombol Simpan.
Future<void> _tutupPesan(WidgetTester tester) async {
  expect(find.text('Templat dipakai. Periksa isinya, lalu tekan Simpan.'), findsOneWidget);
  ScaffoldMessenger.of(tester.element(find.byType(LangkahKabar))).removeCurrentSnackBar();
  await tester.pumpAndSettle();
}

SwitchListTile _saklar(WidgetTester tester, String judul) => tester.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, judul));

/// Kabar formulir survei kecil yang sudah dijawab tiga orang: satu Skala 1-5, satu Ya/Mungkin/Tidak, satu teks.
Kabar _survei() => Kabar(
  id: 'survei',
  programId: idProgramContoh,
  judul: 'Survei kepuasan',
  jenis: JenisKabar.formulir,
  status: StatusKabar.terbit,
  mulai: DateTime.utc(2027, 3, 25),
  jumlahJawaban: 3,
  formulir: const FormulirKabar(
    syaratSertifikat: true,
    pertanyaan: [
      PertanyaanKabar(id: 'puas', label: 'Pengalaman keseluruhan', jenis: JenisPertanyaan.pilihan, wajib: true, opsi: opsiSkala5),
      PertanyaanKabar(id: 'rekomen', label: 'Rekomendasi ke teman', jenis: JenisPertanyaan.pilihan, opsi: opsiYaMungkinTidak),
      PertanyaanKabar(id: 'saran', label: 'Saran', maks: 300),
    ],
  ),
);

Map<String, Object?> _jawabanHasil(String uid, String skala, String? rekomen) => {
  'uid': uid,
  'nama': 'Anggota $uid',
  'peran': 'peserta',
  'kelas': 'A',
  'isian': {
    'puas': {'pilihan': [skala]},
    if (rekomen != null) 'rekomen': {'pilihan': [rekomen]},
  },
  'dikirimMs': sekarangKabar.millisecondsSinceEpoch,
};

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

  testWidgets('/admin/kabar di layar 1920 px: daftar dan editornya di tengah, bilah editor selebar isiannya (A-211)', (tester) async {
    aturLayar(tester, 1920, 1080);
    final repo = FakeRepoBimbel()..isiKabarAdmin([]);
    addTearDown(repo.tutup);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...overrideBimbel(repo: repo, fungsi: FakeFungsiBimbel(), uid: uidAdminContoh, sekarang: sekarangKabar),
          pembuatIdKabarProvider.overrideWithValue(() => 'kab-uji'),
        ],
        child: const MaterialApp(home: HalamanKabarAdmin()),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.getCenter(find.byType(KepalaHalaman)).dx, 960);
    await ketuk(tester, find.text('Buat kabar'));
    final kolom = tester.getRect(find.widgetWithText(TextField, 'Judul'));
    expect(kolom.center.dx, 960);
    expect(tester.getTopLeft(find.widgetWithText(TextButton, 'Daftar kabar')).dx, kolom.left);
    expect(tester.getTopRight(find.widgetWithText(OutlinedButton, 'Terbitkan')).dx, kolom.right);
  });

  testWidgets('daftar disaring menurut status dan jenis; tanpa hasil menampilkan Tampilkan semua', (tester) async {
    final draf = Kabar(id: 'draf-info', programId: idProgramContoh, judul: 'Libur nasional', mulai: DateTime.utc(2027, 3, 20));
    await _pasang(tester, kabar: [_survei(), _kabarFixture(_snbp), draf]);
    expect(find.text('Semua status (3)'), findsOneWidget);
    expect(find.text('Terbit (2)'), findsOneWidget);
    expect(find.text('Draf (1)'), findsOneWidget);
    expect(find.text('Formulir (2)'), findsOneWidget);
    await ketuk(tester, find.byKey(const ValueKey('saring-kabar-status-draf')));
    expect(find.text('Libur nasional'), findsOneWidget);
    expect(find.text('Survei kepuasan'), findsNothing);
    expect(find.text('Menampilkan 1 dari 3 kabar.'), findsOneWidget);
    expect(find.text('Formulir (0)'), findsOneWidget, reason: 'hitungan jenis mengikuti saringan status');
    await ketuk(tester, find.byKey(const ValueKey('saring-kabar-jenis-formulir')));
    expect(find.text('Tidak ada yang cocok'), findsOneWidget);
    await ketuk(tester, find.text('Tampilkan semua'));
    expect(find.byKey(const ValueKey('kabar-admin-draf-info')), findsOneWidget);
    expect(find.byKey(const ValueKey('kabar-admin-survei')), findsOneWidget);
    expect(find.textContaining('Menampilkan'), findsNothing);
  });

  group('program yang sudah tidak berjalan (A-210)', () {
    final draf = Kabar(id: 'draf-info', programId: idProgramContoh, judul: 'Libur nasional', mulai: DateTime.utc(2027, 3, 20));

    for (final (jenis, nama) in [('bimbel', null), ('seminar', 'seminar lama dengan kuota besar')]) {
      testWidgets('$jenis selesai: kabar tetap bisa dibuat, diterbitkan, dan ditarik', (tester) async {
        final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaKabar, {'dibuat': true}, aksi: Kontrak.aksiKelolaKabarSimpan);
        await _pasang(tester, program: programUbah(nama: nama, id: idProgramContoh, timpa: {'status': 'selesai'}), kabar: [_survei(), draf], fungsi: fungsi);
        expect(find.textContaining('Tetap bisa dibuat setelah program selesai.'), findsOneWidget);

        await ketuk(tester, find.text('Survei kepuasan'));
        expect(_aktif(tester, 'Tarik'), isTrue);
        await ketuk(tester, find.text('Daftar kabar'));
        await ketuk(tester, find.text('Libur nasional'));
        expect(_aktif(tester, 'Terbitkan'), isTrue);
        await ketuk(tester, find.text('Daftar kabar'));

        await ketuk(tester, find.text('Buat kabar'));
        await isi(tester, find.widgetWithText(TextField, 'Judul'), 'Survei alumni');
        await ketuk(tester, find.text('Simpan'));
        expect(fungsi.panggilanUntuk(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarSimpan).single.data['judul'], 'Survei alumni');
      });
    }

    testWidgets('sedang dihapus: kabar hanya bisa dibaca', (tester) async {
      await _pasang(tester, program: programUbah(id: idProgramContoh, timpa: {'status': 'dihapus'}), kabar: [_survei()]);
      expect(find.text('Buat kabar'), findsNothing);
      await ketuk(tester, find.text('Survei kepuasan'));
      expect(_aktif(tester, 'Tarik'), isFalse);
      expect(_aktif(tester, 'Simpan'), isFalse);
    });
  });

  group('perubahan belum disimpan', () {
    PenandaSuntingan penanda(WidgetTester tester) => ProviderScope.containerOf(tester.element(find.byType(LangkahKabar))).read(suntinganBelumDisimpanProvider);

    testWidgets('di editor program: melapor lewat saluran (diubah lalu disimpan), bukan lewat penanda rute', (tester) async {
      final lapor = <bool>[];
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaKabar, {'dibuat': true}, aksi: Kontrak.aksiKelolaKabarSimpan);
      await _pasang(tester, fungsi: fungsi, lapor: lapor);
      await ketuk(tester, find.text('Buat kabar'));
      expect(lapor, isEmpty);
      await isi(tester, find.widgetWithText(TextField, 'Judul'), 'Libur nasional');
      expect(lapor, [true]);
      expect(penanda(tester).ada, isFalse, reason: 'editor program yang menjaga, jadi tidak ada dialog ganda');
      await ketuk(tester, find.text('Simpan'));
      expect(lapor, [true, false]);
    });

    testWidgets('tanpa editor program (halaman Kabar umum): dicatat di penanda rute, dilepas sesudah disimpan atau dibuang', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaKabar, {'dibuat': true}, aksi: Kontrak.aksiKelolaKabarSimpan);
      await _pasang(tester, fungsi: fungsi);
      await ketuk(tester, find.text('Buat kabar'));
      expect(penanda(tester).ada, isFalse);
      await isi(tester, find.widgetWithText(TextField, 'Judul'), 'Libur nasional');
      expect(penanda(tester).ada, isTrue);
      await ketuk(tester, find.text('Simpan'));
      expect(penanda(tester).ada, isFalse);
      await isi(tester, find.widgetWithText(TextField, 'Judul'), 'Libur nasional lagi');
      expect(penanda(tester).ada, isTrue);
      await ketuk(tester, find.text('Daftar kabar'));
      expect(find.text('Buang perubahan?'), findsOneWidget);
      await ketuk(tester, find.widgetWithText(FilledButton, 'Buang'));
      expect(penanda(tester).ada, isFalse);
    });
  });

  testWidgets('judul terlalu pendek tidak dikirim', (tester) async {
    final fungsi = await _pasang(tester);
    await ketuk(tester, find.text('Buat kabar'));
    await isi(tester, find.widgetWithText(TextField, 'Judul'), 'ab');
    await ketuk(tester, find.text('Simpan'));
    // Di daftar galat pada dasar formulir, dan sebagai pesan: tombol Simpan ada di puncak, jauh dari daftar itu.
    expect(find.textContaining('Judul kabar minimal 3 karakter.'), findsNWidgets(2));
    expect(find.text('Kabar belum bisa disimpan. Judul kabar minimal 3 karakter.'), findsOneWidget);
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
    // Templat tidak ditawarkan dan syarat sertifikat terkunci (server menolak mengubahnya setelah ada jawaban).
    expect(find.text('Pakai templat survei'), findsNothing);
    expect(_saklar(tester, _sertifikat).onChanged, isNull);
    expect(find.textContaining('Terkunci karena formulir sudah dijawab.'), findsOneWidget);
    final hapusPertanyaan = find.ancestor(of: find.byTooltip('Hapus pertanyaan'), matching: find.byType(IconButton));
    expect(hapusPertanyaan, findsNWidgets(snbp.formulir!.pertanyaan.length));
    for (final e in hapusPertanyaan.evaluate()) {
      expect((e.widget as IconButton).onPressed, isNull);
    }
    // Pertanyaan baru boleh ditambahkan di akhir, tetapi tidak wajib.
    await ketuk(tester, find.text('Tambah teks'));
    expect(find.text('Pertanyaan baru pada formulir yang sudah dijawab tidak boleh wajib.'), findsOneWidget);
    expect(find.byKey(const ValueKey('tab-kabar-hasil')), findsOneWidget);
  });

  testWidgets('bilah atas tetap terlihat: Simpan dan Terbitkan bisa ditekan tanpa menggulir ke bawah', (tester) async {
    final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaKabar, {'dibuat': true}, aksi: Kontrak.aksiKelolaKabarSimpan);
    await _pasang(tester, fungsi: fungsi);
    await tester.tap(find.text('Buat kabar'));
    await tester.pumpAndSettle();
    await isi(tester, find.widgetWithText(TextField, 'Judul'), 'Libur nasional');
    // Gulir isian sampai ujung: bilah atas tidak ikut tergulir.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -5000));
    await tester.pumpAndSettle();
    final simpan = _tombol('Simpan');
    expect(tester.getTopLeft(simpan).dy, lessThan(120));
    expect(tester.getTopLeft(find.text('Daftar kabar')).dy, lessThan(120));
    await tester.tap(simpan);
    await tester.pumpAndSettle();
    expect(fungsi.panggilanUntuk(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarSimpan), hasLength(1));
    // Kabar info tanpa formulir: tidak ada tab Isian dan Hasil.
    expect(find.byKey(const ValueKey('tab-kabar-isian')), findsNothing);
  });

  testWidgets('pertanyaan bisa diciutkan satu per satu dan sekaligus; isiannya tidak hilang', (tester) async {
    await _pasang(tester);
    await ketuk(tester, find.text('Buat kabar'));
    await ketuk(tester, find.text('Formulir'));
    await ketuk(tester, find.text('Tambah teks'));
    expect(find.byKey(const ValueKey('lipat-semua-pertanyaan')), findsNothing, reason: 'satu pertanyaan tidak perlu Ciutkan semua');
    await ketuk(tester, find.text('Tambah teks'));
    final kolom = find.widgetWithText(TextField, 'Pertanyaan');
    expect(kolom, findsNWidgets(2));
    await isi(tester, kolom.first, 'Asal sekolah');
    await ketuk(tester, find.byKey(const ValueKey('lipat-pertanyaan-p1')));
    expect(kolom, findsOneWidget, reason: 'pertanyaan 1 diciutkan');
    expect(find.text('Asal sekolah'), findsOneWidget, reason: 'teks pertanyaan tampil di baris ringkas');
    await ketuk(tester, find.text('Ciutkan semua'));
    expect(kolom, findsNothing);
    expect(find.text('(pertanyaan belum ditulis)'), findsOneWidget);
    await ketuk(tester, find.text('Buka semua'));
    expect(kolom, findsNWidgets(2));
    expect(tester.widget<TextField>(kolom.first).controller!.text, 'Asal sekolah');
    expect(find.text('Ciutkan semua'), findsOneWidget);
  });

  testWidgets('Pakai templat survei: bimbel menawarkan dua templat; Simpan mengirim survei peserta dengan syarat sertifikat', (tester) async {
    final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaKabar, {'dibuat': true}, aksi: Kontrak.aksiKelolaKabarSimpan);
    await _pasang(tester, fungsi: fungsi);
    await ketuk(tester, find.text('Buat kabar'));
    expect(find.text(_sertifikat), findsNothing, reason: 'hanya untuk formulir');
    await ketuk(tester, find.text('Formulir'));
    expect(_saklar(tester, _sertifikat).value, isFalse, reason: 'kabar baru tidak menjadi syarat sertifikat');
    await isi(tester, find.widgetWithText(TextField, 'Judul'), 'Draf lama');
    await ketuk(tester, find.text('Pakai templat survei'));
    expect(find.text('Pilih templat survei'), findsOneWidget);
    expect(find.text('Survei peserta bimbel'), findsOneWidget);
    expect(find.text('Survei tim pengajar bimbel'), findsOneWidget);
    expect(find.text('Survei seminar'), findsNothing);
    expect(find.textContaining('akan diganti'), findsOneWidget);
    await ketuk(tester, find.text('Survei peserta bimbel'));
    expect(find.text('Pilih templat survei'), findsNothing);
    await _tutupPesan(tester);
    expect(_saklar(tester, _sertifikat).value, isTrue);
    expect(_saklar(tester, 'Tampilkan sebagai popup').value, isTrue);
    expect(find.text('10 dari ${Kontrak.batasKabarPertanyaanMaks} pertanyaan · 0 dari ${Kontrak.batasKabarBerkasMaks} unggah berkas'), findsOneWidget);
    await ketuk(tester, find.text('Simpan'));
    final p = fungsi.panggilanUntuk(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarSimpan).single;
    expect(p.data['judul'], 'Survei kepuasan peserta bimbel');
    expect(p.data['isi'] as String, contains('**1** (sangat kurang)'));
    expect(p.data['jenis'], 'formulir');
    expect(p.data['popup'], isTrue);
    expect(p.data['sasaran'], {'peran': ['peserta'], 'kelas': <String>[]});
    final formulir = p.data['formulir'] as Map;
    expect(formulir['syaratSertifikat'], isTrue);
    final pertanyaan = formulir['pertanyaan'] as List;
    expect(pertanyaan, hasLength(10));
    expect(pertanyaan.first, {
      'id': 'puas',
      'label': 'Secara keseluruhan, bagaimana pengalamanmu ikut bimbel ini?',
      'jenis': 'pilihan',
      'wajib': true,
      'opsi': [for (final o in opsiSkala5) o.keMap()],
    });
    expect((pertanyaan.last as Map)['jenis'], 'teks');
    expect((pertanyaan.last as Map)['wajib'], isFalse);
  });

  testWidgets('Sisipkan peringkat tryout hanya di kabar program bimbel: seminar tidak punya tryout (A-200)', (tester) async {
    for (final (program, ada) in [(programContoh(), true), (programContoh(nama: 'seminar lama dengan kuota besar', id: idProgramContoh), false)]) {
      await _pasang(tester, program: program);
      await ketuk(tester, find.text('Buat kabar'));
      expect(find.text('Isi kabar'), findsWidgets);
      expect(find.text('Sisipkan peringkat tryout'), ada ? findsOneWidget : findsNothing, reason: program.judul);
    }
  });

  testWidgets('Pakai templat survei: seminar hanya menawarkan survei seminar untuk peserta', (tester) async {
    final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaKabar, {'dibuat': true}, aksi: Kontrak.aksiKelolaKabarSimpan);
    await _pasang(tester, fungsi: fungsi, program: programContoh(nama: 'seminar lama dengan kuota besar', id: idProgramContoh));
    await ketuk(tester, find.text('Buat kabar'));
    await ketuk(tester, find.text('Pakai templat survei'));
    expect(find.text('Survei seminar'), findsOneWidget);
    expect(find.text('Survei peserta bimbel'), findsNothing);
    expect(find.textContaining('akan diganti'), findsNothing, reason: 'editor masih kosong');
    await ketuk(tester, find.text('Survei seminar'));
    await _tutupPesan(tester);
    await ketuk(tester, find.text('Simpan'));
    final p = fungsi.panggilanUntuk(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarSimpan).single;
    expect(p.data['sasaran'], {'peran': ['peserta'], 'kelas': <String>[]});
    expect(((p.data['formulir'] as Map)['pertanyaan'] as List).map((q) => (q as Map)['id']), ['puas', 'materi', 'pembicara', 'waktu', 'teknis', 'rekomen', 'saran']);
  });

  testWidgets('Skala 1-5: Tambah skala 1-5 dan Pakai skala 1-5 memberi lima opsi pilihan tunggal; syarat sertifikat bisa dinyalakan', (tester) async {
    final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaKabar, {'dibuat': true}, aksi: Kontrak.aksiKelolaKabarSimpan);
    await _pasang(tester, fungsi: fungsi);
    await ketuk(tester, find.text('Buat kabar'));
    await isi(tester, find.widgetWithText(TextField, 'Judul'), 'Penilaian kelas');
    await ketuk(tester, find.text('Formulir'));
    await ketuk(tester, find.text('Tambah skala 1-5'));
    expect(find.widgetWithText(TextField, 'Opsi 5'), findsOneWidget);
    expect(find.text('3 - Cukup'), findsOneWidget);
    await isi(tester, find.widgetWithText(TextField, 'Pertanyaan'), 'Kelas hari ini');
    // Pertanyaan pilihan ganda Ya/Tidak diubah menjadi skala: opsi diganti dan pilihan ganda dimatikan.
    await ketuk(tester, find.text('Tambah pilihan'));
    await isi(tester, find.widgetWithText(TextField, 'Pertanyaan').last, 'Tentor hari ini');
    await ketuk(tester, find.text('Boleh pilih lebih dari satu').last);
    await ketuk(tester, find.text('Pakai skala 1-5').last);
    expect(find.text('5 - Sangat baik'), findsNWidgets(2));
    await ketuk(tester, find.text(_sertifikat));
    await ketuk(tester, find.text('Simpan'));
    final formulir = fungsi.panggilanUntuk(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarSimpan).single.data['formulir'] as Map;
    expect(formulir['syaratSertifikat'], isTrue);
    final pertanyaan = (formulir['pertanyaan'] as List).cast<Map>();
    expect(pertanyaan, hasLength(2));
    for (final q in pertanyaan) {
      expect(q['jenis'], 'pilihan');
      expect(q.containsKey('banyak'), isFalse, reason: 'pilihan tunggal');
      expect(q['opsi'], [for (final o in opsiSkala5) o.keMap()]);
    }
  });

  testWidgets('hasil: ringkasan pilihan tunggal dengan rata-rata Skala 1-5 di atas tabel', (tester) async {
    final fungsi = FakeFungsiBimbel()
      ..atur(Kontrak.callableKelolaKabar, {
        'jumlahJawaban': 3,
        'terpotong': false,
        'jawaban': [_jawabanHasil('u1', 'skala5', 'ya'), _jawabanHasil('u2', 'skala4', 'ya'), _jawabanHasil('u3', 'skala4', null)],
        'belum': <Object?>[],
      }, aksi: Kontrak.aksiKelolaKabarHasil);
    await _pasang(tester, fungsi: fungsi, kabar: [_survei()]);
    expect(find.textContaining('3 jawaban · Syarat sertifikat'), findsOneWidget);
    await ketuk(tester, find.text('Survei kepuasan'));
    expect(find.text('Ringkasan pilihan'), findsNothing, reason: 'hasil baru dimuat saat tabnya dibuka');
    expect(fungsi.panggilanUntuk(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarHasil), isEmpty);
    await ketuk(tester, find.text('Hasil (3 jawaban)'));
    expect(find.text('Ringkasan pilihan'), findsOneWidget);
    expect(find.text('Rata-rata 4,3 dari 5 (3 jawaban)'), findsOneWidget);
    final puas = find.byKey(const ValueKey('ringkasan-puas'));
    expect(find.descendant(of: puas, matching: find.text('2 (67%)')), findsOneWidget);
    expect(find.descendant(of: puas, matching: find.text('1 (33%)')), findsOneWidget);
    final rekomen = find.byKey(const ValueKey('ringkasan-rekomen'));
    expect(find.descendant(of: rekomen, matching: find.text('2 jawaban')), findsOneWidget);
    expect(find.descendant(of: rekomen, matching: find.text('2 (100%)')), findsOneWidget);
    // Teks tidak diringkas; tabel tetap ada.
    expect(find.byKey(const ValueKey('ringkasan-saran')), findsNothing);
    expect(find.byType(DataTable), findsOneWidget);
    // Ringkasan tampil di atas tabel.
    expect(tester.getTopLeft(find.text('Ringkasan pilihan')).dy, lessThan(tester.getTopLeft(find.byType(DataTable)).dy));
    // Kembali ke Isian: kolom judul masih ada, hasil tetap terpasang tanpa memuat ulang.
    expect(find.widgetWithText(TextField, 'Judul'), findsNothing);
    await ketuk(tester, find.byKey(const ValueKey('tab-kabar-isian')));
    expect(find.widgetWithText(TextField, 'Judul'), findsOneWidget);
    await ketuk(tester, find.byKey(const ValueKey('tab-kabar-hasil')));
    expect(fungsi.panggilanUntuk(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarHasil), hasLength(1));
  });
}
