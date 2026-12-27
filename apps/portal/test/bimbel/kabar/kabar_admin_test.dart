import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart' show PendaftarProgram;
import 'package:portal/data/bimbel/model_kabar.dart';
import 'package:portal/data/bimbel/model_program.dart' show ProgramBimbel;
import 'package:portal/halaman/bimbel/admin/halaman_kabar_admin.dart';
import 'package:portal/halaman/bimbel/admin/kabar/hasil_kabar.dart';
import 'package:portal/halaman/bimbel/admin/kabar/susunan_kabar.dart' show opsiSkala5, opsiYaMungkinTidak, opsiYaTidak;
import 'package:portal/halaman/bimbel/admin/langkah_kabar.dart';
import 'package:portal/halaman/bimbel/admin/pemantauan/penyedia.dart' show pembuatIdKabarProvider, pengunduhProvider;
import 'package:portal/halaman/bimbel/admin/widget_program.dart' show SaluranBerubah;
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/util/bimbel/suntingan_belum_disimpan.dart';
import 'package:portal/widget/kepala_halaman.dart';
import 'package:portal/widget/spanduk.dart';

import '../admin/bantu_langkah.dart' show isi, ketuk, programUbah;
import '../bantu/bantu_telusur.dart' show tutupPesan;
import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import '../bersama/bantu_bersama.dart' show aturLayar, siapkanLokal;
import 'bantu_kabar.dart';

// Langkah Kabar editor program: kabar baru tersimpan sebagai draf, Terbitkan menyimpan dulu, batas pembangun formulir, kunci
// perubahan pada formulir yang sudah dijawab, templat survei, Skala 1-5, syarat sertifikat, ringkasan hasil, tanda pada isian yang
// salah, kabar yang diubah atau dihapus admin lain, dan sasaran kabar seminar.

const _snbp = 'formulir SNBP terbit untuk peserta kelas A dan B, pertanyaan bersyarat dan berkas';

Kabar _kabarFixture(String nama) {
  final k = kasusSah('kabar').firstWhere((x) => x.nama == nama);
  return Kabar.dariMap(k.id, k.data, programId: idProgramContoh);
}

/// [lapor]: pasang di dalam [SaluranBerubah] seperti di editor program, dan catat laporannya.
Future<FakeFungsiBimbel> _pasang(
  WidgetTester tester, {
  List<Kabar> kabar = const [],
  FakeFungsiBimbel? fungsi,
  ProgramBimbel? program,
  List<bool>? lapor,
}) async => (await _pasangRepo(tester, kabar: kabar, fungsi: fungsi, program: program, lapor: lapor)).fungsi;

/// [_pasang] yang juga mengembalikan repo, untuk kabar yang berubah lewat alirannya selagi editornya terbuka.
Future<({FakeFungsiBimbel fungsi, FakeRepoBimbel repo})> _pasangRepo(
  WidgetTester tester, {
  List<Kabar> kabar = const [],
  FakeFungsiBimbel? fungsi,
  ProgramBimbel? program,
  List<bool>? lapor,
}) async {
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
  return (fungsi: f, repo: repo);
}

/// Fungsi palsu yang menerima simpan, terbit, dan tarik.
FakeFungsiBimbel _fungsiKabar() => FakeFungsiBimbel()
  ..atur(Kontrak.callableKelolaKabar, {'dibuat': false}, aksi: Kontrak.aksiKelolaKabarSimpan)
  ..atur(Kontrak.callableKelolaKabar, {'status': 'terbit'}, aksi: Kontrak.aksiKelolaKabarTerbit)
  ..atur(Kontrak.callableKelolaKabar, {'status': 'ditarik'}, aksi: Kontrak.aksiKelolaKabarTarik);

List<PanggilanFungsi> _simpanan(FakeFungsiBimbel f) => f.panggilanUntuk(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarSimpan);

/// Pertanyaan formulir pada simpanan terakhir.
List<Map<Object?, Object?>> _pertanyaanTerkirim(FakeFungsiBimbel f) =>
    ((_simpanan(f).last.data['formulir'] as Map)['pertanyaan'] as List).cast<Map<Object?, Object?>>();

/// Kabar formulir draf berisi [pertanyaan].
Kabar _drafFormulir(List<PertanyaanKabar> pertanyaan) => Kabar(
  id: 'draf-form',
  programId: idProgramContoh,
  judul: 'Formulir contoh',
  jenis: JenisKabar.formulir,
  mulai: DateTime.utc(2027, 3, 25),
  formulir: FormulirKabar(pertanyaan: pertanyaan),
);

/// Buka editor kabar formulir draf berisi [pertanyaan].
Future<FakeFungsiBimbel> _bukaFormulir(WidgetTester tester, List<PertanyaanKabar> pertanyaan) async {
  final fungsi = await _pasang(tester, fungsi: _fungsiKabar(), kabar: [_drafFormulir(pertanyaan)]);
  await ketuk(tester, find.text('Formulir contoh'));
  return fungsi;
}

/// Kartu pertanyaan berid [id] di pembangun formulir.
Finder _kartu(String id) => find.byKey(ValueKey('pertanyaan-$id'));

Finder _diKartu(String id, Finder apa) => find.descendant(of: _kartu(id), matching: apa);

/// Pilihan jenis [label] di kartu pertanyaan [id].
Finder _jenis(String id, String label) => _diKartu(id, find.descendant(of: find.byType(SegmentedButton<JenisPertanyaan>), matching: find.text(label)));

String _isiKolom(WidgetTester tester, Finder kolom) => tester.widget<TextField>(kolom).controller!.text;

Finder _tombolDialog(String teks) => find.descendant(of: find.byType(AlertDialog), matching: find.text(teks));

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

/// Gulir isian editor sampai dasarnya. Yang pertama menggulir di kabar berformulir adalah deretan tabnya, jadi dicari yang vertikal.
Future<void> _keDasar(WidgetTester tester) async {
  await tester.drag(find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first, const Offset(0, -9000));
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
    // Di bawah kolomnya, di daftar galat pada dasar formulir, dan sebagai pesan: tombol Simpan ada di puncak, jauh dari daftar itu.
    expect(find.textContaining('Judul kabar minimal 3 karakter.'), findsNWidgets(3));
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

  testWidgets('Pakai templat survei: seminar hanya menawarkan survei seminar, untuk peserta yang tercatat hadir', (tester) async {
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
    // Seminar hanya punya peserta, jadi sasarannya selalu semua yang diterima (A-217).
    expect(p.data['sasaran'], {'peran': <String>[], 'kelas': <String>[]});
    expect((p.data['formulir'] as Map)['syaratSertifikat'], isTrue);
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

  group('hasil formulir (A-218)', () {
    /// Tab Hasil dari [kabar] dengan jawaban server [hasil].
    Future<FakeFungsiBimbel> bukaHasil(WidgetTester tester, Kabar kabar, Map<String, Object?> hasil) async {
      final fungsi = FakeFungsiBimbel()
        ..atur(Kontrak.callableKelolaKabar, {'jumlahJawaban': (hasil['jawaban'] as List?)?.length ?? 0, 'terpotong': false, ...hasil}, aksi: Kontrak.aksiKelolaKabarHasil);
      await _pasang(tester, fungsi: fungsi, kabar: [kabar]);
      await ketuk(tester, find.text(kabar.judul));
      await ketuk(tester, find.byKey(const ValueKey('tab-kabar-hasil')));
      return fungsi;
    }

    testWidgets('yang menanggapi tanpa menjawab disebut terpisah', (tester) async {
      await bukaHasil(tester, _survei(), {
        'jawaban': [
          _jawabanHasil('u1', 'skala5', 'ya'),
          {..._jawabanHasil('u2', 'skala4', null), 'isian': <String, Object?>{}},
        ],
        'belum': [
          {'uid': 'u3', 'nama': 'Anggota u3', 'peran': 'peserta', 'kelas': 'B'},
        ],
      });
      expect(find.text('Sudah menanggapi, belum menjawab pertanyaan (1)'), findsOneWidget);
      expect(find.text('Anggota u2 · Peserta · A'), findsOneWidget);
      expect(find.text('Belum mengisi (1)'), findsOneWidget);
    });

    /// [HasilKabarAdmin] sendirian, dengan [kabar] yang bisa berganti seperti dari alirannya. [jawab] = jawaban server per panggilan.
    Future<({List<(String, String)> unduhan, ValueNotifier<Kabar> kabar, FakeFungsiBimbel fungsi})> pasang(
      WidgetTester tester,
      Kabar kabar,
      Map<String, Object?> Function() jawab, {
      List<PendaftarProgram> pendaftar = const [],
      Object? galatPendaftar,
      double lebar = 1280,
      double tinggi = 1000,
      double skala = 1,
      List<Override> tambahan = const [],
    }) async {
      aturLayar(tester, lebar, tinggi);
      tester.platformDispatcher.textScaleFactorTestValue = skala;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final repo = FakeRepoBimbel()..isiPendaftarProgram(idProgramContoh, pendaftar);
      if (galatPendaftar != null) repo.gagal(KunciRepo.pendaftarProgram(idProgramContoh), galatPendaftar);
      addTearDown(repo.tutup);
      final fungsi = FakeFungsiBimbel()
        ..aturDengan(Kontrak.callableKelolaKabar, (_) {
          final h = jawab();
          return {'jumlahJawaban': (h['jawaban']! as List).length, 'terpotong': false, 'belum': <Object?>[], ...h};
        }, aksi: Kontrak.aksiKelolaKabarHasil);
      final kini = ValueNotifier(kabar);
      addTearDown(kini.dispose);
      final unduhan = <(String, String)>[];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...overrideBimbel(repo: repo, fungsi: fungsi, uid: uidAdminContoh, sekarang: sekarangKabar),
            pengunduhProvider.overrideWithValue((nama, isi, {String mime = 'text/plain'}) async => unduhan.add((nama, isi))),
            ...tambahan,
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: ValueListenableBuilder(valueListenable: kini, builder: (_, k, _) => HasilKabarAdmin(programId: idProgramContoh, kabar: k)),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return (unduhan: unduhan, kabar: kini, fungsi: fungsi);
    }

    /// Kabar terbit dengan [formulir] dan [jumlah] jawaban.
    Kabar terbit(FormulirKabar formulir, {int jumlah = 0}) => Kabar(
      id: 'survei',
      programId: idProgramContoh,
      judul: 'Survei kepuasan',
      jenis: JenisKabar.formulir,
      status: StatusKabar.terbit,
      formulir: formulir,
      jumlahJawaban: jumlah,
    );
    Map<String, Object?> jawaban(String uid, Map<String, Object?> isian, {String nama = 'Alya Rahmawati', String? kelas}) => {
      'uid': uid,
      'nama': nama,
      'peran': 'peserta',
      'kelas': kelas,
      'isian': isian,
      'dikirimMs': sekarangKabar.millisecondsSinceEpoch,
    };
    const saran = FormulirKabar(pertanyaan: [PertanyaanKabar(id: 'saran', label: 'Saran', jenis: JenisPertanyaan.teks, maks: 1000)]);

    for (final (lebar, skala) in [(1280.0, 1.0), (360.0, 2.0)]) {
      testWidgets('jawaban teks terbaca utuh: yang sedang meninggikan barisnya, yang panjang lewat Baca lengkap ($lebar px, ${skala * 100}%)', (tester) async {
        final sedang = 'Kata demi kata ' * 10;
        final panjang = 'Kalimat yang panjang sekali ' * 22;
        await pasang(tester, terbit(saran), () => {
          'jawaban': [
            jawaban('u1', {'saran': {'teks': sedang}}),
            jawaban('u2', {'saran': {'teks': panjang}}, nama: 'Budi'),
          ],
        }, lebar: lebar, skala: skala);
        expect(tester.widget<Text>(find.text(sedang)).maxLines, isNull);
        final tinggi = tester.getSize(find.text(sedang)).height;
        expect(tinggi, greaterThan(48));
        expect(tester.getSize(find.ancestor(of: find.text(sedang), matching: find.byType(Padding)).first).height, greaterThanOrEqualTo(tinggi + 16));
        expect(find.text('Baca lengkap'), findsOneWidget);
        await tester.ensureVisible(find.text('Baca lengkap'));
        await tester.pumpAndSettle();
        await ketuk(tester, find.text('Baca lengkap'));
        final dialog = find.byType(AlertDialog);
        expect(find.descendant(of: dialog, matching: find.text('Budi · Saran')), findsOneWidget);
        expect(tester.widget<SelectableText>(find.descendant(of: dialog, matching: find.byType(SelectableText))).data, panjang);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('tabel lebar punya batang gulir yang selalu tampil; kolom Kelas hanya bila ada yang berkelas', (tester) async {
      final lima = FormulirKabar(pertanyaan: [for (var i = 1; i <= 5; i++) PertanyaanKabar(id: 'q$i', label: 'Pertanyaan yang cukup panjang nomor $i', jenis: JenisPertanyaan.teks)]);
      final isian = {for (var i = 1; i <= 5; i++) 'q$i': {'teks': 'Jawaban nomor $i yang lebarnya wajar'}};
      String? kelas;
      final h = await pasang(tester, terbit(lima), () => {
        'jawaban': [jawaban('u1', isian), jawaban('u2', isian, kelas: kelas)],
      });
      final batang = tester.widget<Scrollbar>(find.ancestor(of: find.byType(DataTable), matching: find.byType(Scrollbar)).first);
      expect(batang.thumbVisibility, isTrue);
      batang.controller!.jumpTo(batang.controller!.position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(find.text('Dikirim').hitTestable(), findsOneWidget);
      expect(find.text('Kelas'), findsNothing);
      kelas = 'B';
      await ketuk(tester, find.text('Muat ulang'));
      expect(find.text('Kelas'), findsOneWidget);
      expect(h.fungsi.panggilan, hasLength(2));
    });

    final belum = [
      {'uid': 'u2', 'nama': 'Budi Santoso', 'peran': 'peserta', 'kelas': null},
      {'uid': 'u3', 'nama': 'Citra', 'peran': 'peserta', 'kelas': null},
    ];
    PendaftarProgram pendaftar(String uid, String noHp) => PendaftarProgram.dariMap(uid, {
      'uid': uid,
      'peran': 'peserta',
      'data': {'nama': uid, 'noHp': noHp},
    }, programIdInduk: idProgramContoh);

    testWidgets('pengumuman penerimaan: kata menanggapi, dan CSV memuat yang belum dengan nomor WhatsApp-nya', (tester) async {
      final h = await pasang(
        tester,
        terbit(const FormulirKabar(labelKonfirmasi: 'Sudah bergabung'), jumlah: 1),
        () => {
          'jawaban': [jawaban('u1', const {})],
          'belum': belum,
        },
        pendaftar: [pendaftar('u1', '081111111111'), pendaftar('u2', '081234567890')],
      );
      expect(find.text('Tanggapan'), findsOneWidget);
      expect(find.text('1 sudah menanggapi, 2 belum'), findsOneWidget);
      expect(find.text('Belum menanggapi (2)'), findsOneWidget);
      expect(find.textContaining(RegExp('formulir|mengisi', caseSensitive: false)), findsNothing);
      await ketuk(tester, find.text('Unduh CSV'));
      final baris = h.unduhan.single.$2.split('\n').map((b) => b.split(';')).toList();
      expect(baris.first.take(5), ['Nama', 'Status', 'Peran', 'Nomor WhatsApp', 'Kelas']);
      expect(baris.skip(1).map((b) => b.take(4).join(';')), [
        'Alya Rahmawati;Sudah;Peserta;',
        'Budi Santoso;Belum;Peserta;0812 3456 7890',
        'Citra;Belum;Peserta;',
      ]);
    });

    testWidgets('belum ada satu pun jawaban: CSV tetap bisa diunduh, dan formulir biasa tetap memakai kata mengisi', (tester) async {
      final h = await pasang(tester, terbit(saran), () => {'jawaban': <Object?>[], 'belum': belum});
      expect(find.text('0 jawaban · 2 belum mengisi'), findsOneWidget);
      expect(find.text('Belum ada jawaban'), findsOneWidget);
      await ketuk(tester, find.text('Unduh CSV'));
      expect(h.unduhan.single.$2.split('\n'), hasLength(3));
    });

    testWidgets('daftar pendaftar gagal dimuat: CSV tetap diunduh tanpa nomor', (tester) async {
      final h = await pasang(
        tester,
        terbit(saran),
        () => {'jawaban': <Object?>[], 'belum': belum},
        galatPendaftar: StateError('putus'),
      );
      await ketuk(tester, find.text('Unduh CSV'));
      expect(h.unduhan.single.$2, contains('Budi Santoso;Belum;Peserta;;'));
    });

    testWidgets('pertanyaan yang boleh dijawab lebih dari satu ikut diringkas, dan CSV memisahkannya dengan titik koma', (tester) async {
      const minat = FormulirKabar(
        pertanyaan: [
          PertanyaanKabar(
            id: 'minat',
            label: 'Minat',
            jenis: JenisPertanyaan.pilihan,
            banyak: true,
            opsi: [OpsiKabar(id: 'a', label: 'Tryout'), OpsiKabar(id: 'b', label: 'Seminar, daring'), OpsiKabar(id: 'c', label: 'Konsultasi')],
          ),
        ],
      );
      Map<String, Object?> pilih(String uid, List<String> id) => jawaban(uid, {'minat': {'pilihan': id}});
      final h = await pasang(tester, terbit(minat), () => {
        'jawaban': [pilih('u1', ['a', 'b']), pilih('u2', ['a']), pilih('u3', ['c'])],
      });
      final kartu = find.byKey(const ValueKey('ringkasan-minat'));
      expect(find.descendant(of: kartu, matching: find.text('3 orang menjawab, boleh pilih lebih dari satu')), findsOneWidget);
      expect(find.descendant(of: kartu, matching: find.text('2 (67%)')), findsOneWidget);
      await ketuk(tester, find.text('Unduh CSV'));
      expect(h.unduhan.single.$2, contains('"Tryout; Seminar, daring"'));
    });

    testWidgets('jawaban yang masuk belakangan ditandai; Muat ulang dan Unduh CSV mengambil yang terbaru', (tester) async {
      var jumlah = 3;
      List<Map<String, Object?>> semua() => [for (var i = 1; i <= jumlah; i++) jawaban('u$i', {'saran': {'teks': 'Saran $i'}})];
      final h = await pasang(tester, terbit(saran, jumlah: 5), () => {'jawaban': semua()});
      final baru = find.text('Ada jawaban baru.');
      expect(baru, findsNothing, reason: 'hitungan kabar yang sejak awal berbeda bukan jawaban baru');
      jumlah = 4;
      h.kabar.value = terbit(saran, jumlah: 6);
      await tester.pumpAndSettle();
      expect(baru, findsOneWidget);
      await ketuk(tester, find.descendant(of: find.byType(Spanduk), matching: find.text('Muat ulang')));
      expect(baru, findsNothing);
      expect(find.text('Saran 4'), findsOneWidget);
      jumlah = 5;
      await ketuk(tester, find.text('Unduh CSV'));
      expect(h.unduhan.single.$2, contains('Saran 5'));
      expect(h.fungsi.panggilan, hasLength(3));
    });

    testWidgets('server membetulkan hitungan kabarnya: bukan jawaban baru, dan jawaban sesudahnya tetap ditandai (A-203)', (tester) async {
      final baru = find.text('Ada jawaban baru.');
      final h = await pasang(tester, terbit(saran, jumlah: 3), () => {
        'jawaban': [
          jawaban('u1', {'saran': {'teks': 'Satu'}}),
          jawaban('u2', {'saran': {'teks': 'Dua'}}),
        ],
      });
      h.kabar.value = terbit(saran, jumlah: 2);
      await tester.pumpAndSettle();
      expect(baru, findsNothing);
      h.kabar.value = terbit(saran, jumlah: 3);
      await tester.pumpAndSettle();
      expect(baru, findsOneWidget);
    });

    testWidgets('Unduh CSV yang gagal memuat: tidak ada unduhan, sebabnya tampil, dan tabelnya tetap ada', (tester) async {
      var gagal = false;
      final h = await pasang(
        tester,
        terbit(saran),
        () => gagal
            ? throw const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau)
            : {'jawaban': [jawaban('u1', {'saran': {'teks': 'Bagus'}})]},
      );
      gagal = true;
      await ketuk(tester, find.text('Unduh CSV'));
      expect(h.unduhan, isEmpty);
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
      expect(find.text('Bagus'), findsOneWidget);
    });

    testWidgets('berkas diunduh dengan nama pengirimnya', (tester) async {
      final unduhan = <String>[];
      final h = await pasang(
        tester,
        terbit(const FormulirKabar(pertanyaan: [PertanyaanKabar(id: 'kartu', label: 'Kartu pelajar', jenis: JenisPertanyaan.berkas)])),
        () => {
          'jawaban': [
            jawaban('u1', {'kartu': {'berkas': {'nama': 'kartu pelajar.pdf', 'tipe': 'application/pdf', 'ukuran': 9}}}),
          ],
        },
        tambahan: [pengunduhByteProvider.overrideWithValue((nama, data, {mime = ''}) async => unduhan.add(nama))],
      );
      h.fungsi.atur(
        Kontrak.callableKelolaKabar,
        {'nama': 'kartu pelajar.pdf', 'tipe': 'application/pdf', 'base64': base64Encode('%PDF-1.7'.codeUnits)},
        aksi: Kontrak.aksiKelolaKabarAmbilBerkasJawaban,
      );
      await ketuk(tester, find.text('Lihat berkas'));
      await ketuk(tester, find.text('Unduh'));
      expect(unduhan, ['Alya Rahmawati - kartu pelajar.pdf']);
    });

    testWidgets('semua sudah menjawab: tanpa kelompok itu', (tester) async {
      await bukaHasil(tester, _survei(), {
        'jawaban': [_jawabanHasil('u1', 'skala5', 'ya')],
        'belum': <Object?>[],
      });
      expect(find.textContaining('belum menjawab pertanyaan'), findsNothing);
    });
  });

  group('pembangun formulir: yang tampil sama dengan yang tersimpan (A-217)', () {
    testWidgets('jenis diganti bolak-balik: opsi dan batas karakter lama tidak tertinggal di kolomnya', (tester) async {
      final fungsi = await _bukaFormulir(tester, const [PertanyaanKabar(id: 'p1', label: 'Ikut?', jenis: JenisPertanyaan.pilihan, opsi: opsiYaTidak)]);
      final opsi1 = find.widgetWithText(TextField, 'Opsi 1');
      final batas = find.widgetWithText(TextField, 'Batas karakter jawaban');
      await isi(tester, opsi1, 'Setuju');
      await ketuk(tester, _jenis('p1', 'Teks'));
      await isi(tester, batas, '100');
      await ketuk(tester, _jenis('p1', 'Pilihan'));
      expect(_isiKolom(tester, opsi1), 'Ya');
      await ketuk(tester, find.text('Simpan'));
      expect(_pertanyaanTerkirim(fungsi).single['opsi'], [for (final o in opsiYaTidak) o.keMap()]);
      await ketuk(tester, _jenis('p1', 'Teks'));
      expect(_isiKolom(tester, batas), '${Kontrak.batasKabarTeksBawaan}');
      await ketuk(tester, find.text('Simpan'));
      expect(_pertanyaanTerkirim(fungsi).single.containsKey('maks'), isFalse, reason: 'batas bawaan');
    });

    testWidgets('memilih jenis yang sama tidak mengubah isiannya', (tester) async {
      await _bukaFormulir(tester, const [PertanyaanKabar(id: 'p1', label: 'Ikut?', jenis: JenisPertanyaan.pilihan, opsi: opsiYaTidak)]);
      final opsi1 = find.widgetWithText(TextField, 'Opsi 1');
      await isi(tester, opsi1, 'Setuju');
      await ketuk(tester, _jenis('p1', 'Pilihan'));
      expect(_isiKolom(tester, opsi1), 'Setuju');
    });
  });

  group('pembangun formulir: syarat tampil yang tidak berlaku lagi (A-217)', () {
    const tanya = PertanyaanKabar(id: 'p1', label: 'Lolos?', jenis: JenisPertanyaan.pilihan, opsi: opsiYaMungkinTidak);
    const bersyarat = PertanyaanKabar(id: 'p2', label: 'Kampus', wajib: true, tampilJika: (id: 'p1', nilai: 'ya'));
    const syaratLama = 'Syarat lama tidak berlaku lagi';
    const salahRujukan = 'Syarat tampil hanya boleh merujuk pertanyaan pilihan sebelumnya yang tidak bersyarat.';
    const salahOpsi = 'Pilih jawaban yang membuat pertanyaan ini tampil.';

    testWidgets('dinaikkan: syaratnya ditandai dan Simpan ditahan; diturunkan lagi: syaratnya kembali seperti semula', (tester) async {
      final fungsi = await _bukaFormulir(tester, const [tanya, bersyarat]);
      expect(find.text(syaratLama), findsNothing);
      await ketuk(tester, _diKartu('p2', find.byTooltip('Naikkan')));
      expect(find.text(syaratLama), findsOneWidget);
      expect(find.text(salahRujukan), findsOneWidget);
      await ketuk(tester, find.text('Simpan'));
      expect(_simpanan(fungsi), isEmpty);
      await tutupPesan(tester);
      await ketuk(tester, _diKartu('p2', find.byTooltip('Turunkan')));
      expect(find.text(syaratLama), findsNothing);
      expect(find.text(salahRujukan), findsNothing);
      await ketuk(tester, find.text('Simpan'));
      expect(_pertanyaanTerkirim(fungsi).last['tampilJika'], {'id': 'p1', 'nilai': 'ya'});
    });

    for (final (nama, rusak, pesan) in <(String, Future<void> Function(WidgetTester), String)>[
      ('pertanyaan rujukannya menjadi teks', (t) => ketuk(t, _jenis('p1', 'Teks')), salahRujukan),
      ('opsi rujukannya dihapus', (t) => ketuk(t, _diKartu('p1', find.byTooltip('Hapus opsi')).first), salahOpsi),
      (
        'pertanyaan rujukannya dihapus',
        (t) async {
          await ketuk(t, _diKartu('p1', find.byTooltip('Hapus pertanyaan')));
          await ketuk(t, _tombolDialog('Hapus'));
        },
        salahRujukan,
      ),
    ]) {
      testWidgets('$nama: syaratnya ditandai, dan memilih Selalu menghapusnya', (tester) async {
        final fungsi = await _bukaFormulir(tester, const [tanya, bersyarat]);
        await rusak(tester);
        expect(find.text(syaratLama), findsOneWidget);
        expect(find.text(pesan), findsOneWidget);
        await ketuk(tester, find.text('Simpan'));
        expect(_simpanan(fungsi), isEmpty);
        await tutupPesan(tester);
        await ketuk(tester, _diKartu('p2', find.byType(DropdownButtonFormField<String>)));
        await tester.tap(find.text('Selalu').last);
        await tester.pumpAndSettle();
        expect(find.text(syaratLama), findsNothing);
        expect(find.text(pesan), findsNothing);
        await ketuk(tester, find.text('Simpan'));
        expect(_pertanyaanTerkirim(fungsi).last.containsKey('tampilJika'), isFalse);
      });
    }

    testWidgets('kartu yang diciutkan tetap menulis Wajib dan Bersyarat', (tester) async {
      await _bukaFormulir(tester, const [tanya, bersyarat]);
      await ketuk(tester, find.text('Ciutkan semua'));
      expect(_diKartu('p2', find.text('Wajib')), findsOneWidget);
      expect(_diKartu('p2', find.text('Bersyarat')), findsOneWidget);
      expect(_diKartu('p1', find.text('Wajib')), findsNothing);
      expect(_diKartu('p1', find.text('Bersyarat')), findsNothing);
    });
  });

  group('pembangun formulir: ketikan tidak hilang tanpa bertanya (A-217)', () {
    const hari = PertanyaanKabar(
      id: 'p1',
      label: 'Hari',
      jenis: JenisPertanyaan.pilihan,
      banyak: true,
      opsi: [OpsiKabar(id: 'o1', label: 'Senin'), OpsiKabar(id: 'o2', label: 'Selasa'), OpsiKabar(id: 'o3', label: 'Rabu'), OpsiKabar(id: 'o4', label: 'Kamis')],
    );

    testWidgets('Hapus pertanyaan yang sudah berisi bertanya dulu; yang masih kosong langsung dihapus', (tester) async {
      await _bukaFormulir(tester, const [hari, PertanyaanKabar(id: 'p2')]);
      await ketuk(tester, _diKartu('p2', find.byTooltip('Hapus pertanyaan')));
      expect(find.byType(AlertDialog), findsNothing);
      expect(_kartu('p2'), findsNothing);
      await ketuk(tester, _diKartu('p1', find.byTooltip('Hapus pertanyaan')));
      expect(find.text('Hapus pertanyaan ini?'), findsOneWidget);
      expect(find.text('Pertanyaan 1 dan semua isinya dihapus dari formulir.'), findsOneWidget);
      await ketuk(tester, _tombolDialog('Batal'));
      expect(_kartu('p1'), findsOneWidget);
      await ketuk(tester, _diKartu('p1', find.byTooltip('Hapus pertanyaan')));
      await ketuk(tester, _tombolDialog('Hapus'));
      expect(_kartu('p1'), findsNothing);
    });

    testWidgets('opsi yang ditulis sendiri: Pakai skala 1-5 dan Pakai Ya/Tidak bertanya dulu; opsi siap pakai langsung diganti', (tester) async {
      await _bukaFormulir(tester, const [hari]);
      final opsi1 = find.widgetWithText(TextField, 'Opsi 1');
      await ketuk(tester, find.text('Pakai skala 1-5'));
      expect(find.text('Ganti semua opsi?'), findsOneWidget);
      expect(find.text('4 opsi yang sudah kamu tulis diganti dengan skala 1 sampai 5.'), findsOneWidget);
      await ketuk(tester, _tombolDialog('Batal'));
      expect(_isiKolom(tester, opsi1), 'Senin');
      expect(find.widgetWithText(TextField, 'Opsi 4'), findsOneWidget);
      await ketuk(tester, find.text('Pakai Ya/Tidak'));
      expect(find.text('4 opsi yang sudah kamu tulis diganti dengan Ya dan Tidak.'), findsOneWidget);
      await ketuk(tester, _tombolDialog('Ganti'));
      expect(_isiKolom(tester, opsi1), 'Ya');
      expect(find.widgetWithText(TextField, 'Opsi 3'), findsNothing);
      await ketuk(tester, find.text('Pakai skala 1-5'));
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('5 - Sangat baik'), findsOneWidget);
    });
  });

  group('isian yang salah ditandai dan ditunjukkan (A-217)', () {
    List<PertanyaanKabar> lima({Set<int> kosong = const {}}) => [
      for (var i = 1; i <= 5; i++) PertanyaanKabar(id: 'p$i', label: kosong.contains(i) ? '' : 'Tanya $i'),
    ];
    const belumDitulis = 'Tulis pertanyaannya.';

    testWidgets('pertanyaan yang salah dibuka, digulir ke layar, dan ditandai sampai dibetulkan', (tester) async {
      final fungsi = await _bukaFormulir(tester, lima(kosong: {2, 4}));
      expect(find.text(belumDitulis), findsNothing, reason: 'belum pernah ditekan Simpan');
      await ketuk(tester, find.byKey(const ValueKey('lipat-pertanyaan-p2')));
      await ketuk(tester, find.byKey(const ValueKey('lipat-pertanyaan-p4')));
      expect(_diKartu('p4', find.text('Perlu diperbaiki')), findsNothing);
      await _keDasar(tester);
      await tester.tap(_tombol('Simpan'));
      await tester.pumpAndSettle();
      expect(find.text('Kabar belum bisa disimpan. Pertanyaan 2: tulis pertanyaannya.'), findsOneWidget);
      final kolom = _diKartu('p2', find.widgetWithText(TextField, 'Pertanyaan'));
      expect(kolom, findsOneWidget, reason: 'kartunya dibuka');
      expect(_diKartu('p2', find.text(belumDitulis)), findsOneWidget);
      final kotak = tester.getRect(kolom);
      expect(kotak.top, greaterThan(100));
      expect(kotak.bottom, lessThan(1000));
      expect(_diKartu('p4', find.text('Perlu diperbaiki')), findsOneWidget, reason: 'yang masih diciutkan diberi tanda');
      await isi(tester, kolom, 'Tanya 2');
      expect(_diKartu('p2', find.text(belumDitulis)), findsNothing);
      expect(_simpanan(fungsi), isEmpty);
    });

    testWidgets('judul kosong: digulir ke Judul dan ditandai', (tester) async {
      await _bukaFormulir(tester, lima());
      await isi(tester, find.widgetWithText(TextField, 'Judul'), '');
      await _keDasar(tester);
      final judul = find.widgetWithText(TextField, 'Judul');
      expect(tester.getRect(judul).bottom, lessThan(0));
      await tester.tap(_tombol('Simpan'));
      await tester.pumpAndSettle();
      expect(tester.getRect(judul).top, greaterThan(50));
      expect(tester.widget<TextField>(judul).decoration!.errorText, 'Judul kabar minimal 3 karakter.');
      await isi(tester, judul, 'Survei');
      expect(tester.widget<TextField>(judul).decoration!.errorText, isNull);
    });

    testWidgets('waktu selesai sebelum mulai ditulis merah di bawah tombol waktunya', (tester) async {
      final terbalik = Kabar(id: 'k1', programId: idProgramContoh, judul: 'Terbalik', mulai: DateTime.utc(2027, 3, 25), sampai: DateTime.utc(2027, 3, 24));
      await _pasang(tester, fungsi: _fungsiKabar(), kabar: [terbalik]);
      await ketuk(tester, find.text('Terbalik'));
      const pesan = 'Waktu selesai harus setelah waktu mulai.';
      expect(find.text(pesan), findsNothing);
      await ketuk(tester, find.text('Simpan'));
      expect(find.text(pesan), findsOneWidget);
      expect(tester.getTopLeft(find.text(pesan)).dy, greaterThan(tester.getTopLeft(find.textContaining('Selesai: ')).dy));
    });

    testWidgets('templat dipakai sesudah Simpan ditolak: pertanyaannya terpasang tanpa tanda', (tester) async {
      await _bukaFormulir(tester, lima(kosong: {1}));
      await ketuk(tester, find.text('Simpan'));
      expect(_diKartu('p1', find.text(belumDitulis)), findsOneWidget);
      await tutupPesan(tester);
      await ketuk(tester, find.text('Pakai templat survei'));
      await ketuk(tester, find.text('Survei peserta bimbel'));
      await _tutupPesan(tester);
      expect(_kartu('puas'), findsOneWidget);
      expect(find.text(belumDitulis), findsNothing);
      expect(find.text('Perlu diperbaiki'), findsNothing);
    });
  });

  group('waktu selesai (A-217)', () {
    final kemarin = DateTime.utc(2027, 3, 25, 3);
    Kabar lewat(StatusKabar status) => Kabar(
      id: 'lewat',
      programId: idProgramContoh,
      judul: 'Tryout ditunda',
      mulai: DateTime.utc(2027, 3, 20),
      sampai: kemarin,
      status: status,
      terbitPada: status == StatusKabar.draf ? null : DateTime.utc(2027, 3, 20),
    );

    testWidgets('daftar menulis waktu selesai, dan Berakhir sesudah lewat', (tester) async {
      await _pasang(tester, kabar: [lewat(StatusKabar.terbit)]);
      expect(find.textContaining('Berakhir · Mulai'), findsOneWidget);
      expect(find.textContaining('Selesai 25 Mar 2027'), findsOneWidget);
      await ketuk(tester, find.text('Tryout ditunda'));
      expect(find.text('Berakhir'), findsOneWidget);
    });

    testWidgets('Terbitkan ditolak selama waktu selesainya sudah lewat', (tester) async {
      final fungsi = await _pasang(tester, fungsi: _fungsiKabar(), kabar: [lewat(StatusKabar.draf)]);
      await ketuk(tester, find.text('Tryout ditunda'));
      await ketuk(tester, find.text('Terbitkan'));
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Waktu selesai kabar ini sudah lewat. Ubah atau hapus waktu selesainya dulu.'), findsOneWidget);
      expect(fungsi.panggilan, isEmpty);
      await tutupPesan(tester);
      await ketuk(tester, find.byTooltip('Kosongkan Selesai'));
      await ketuk(tester, find.text('Terbitkan'));
      await ketuk(tester, _tombolDialog('Terbitkan'));
      expect(fungsi.kunciPanggilan, ['${Kontrak.callableKelolaKabar}.simpan', '${Kontrak.callableKelolaKabar}.terbit']);
    });

    testWidgets('kabar terbit tetap bisa disimpan dengan waktu selesai yang sudah lewat, dan dialognya menjelaskan cara mengirim koreksi', (tester) async {
      final fungsi = await _pasang(tester, fungsi: _fungsiKabar(), kabar: [lewat(StatusKabar.terbit)]);
      await ketuk(tester, find.text('Tryout ditunda'));
      await isi(tester, find.widgetWithText(TextField, 'Judul'), 'Tryout ditunda sehari');
      await ketuk(tester, find.text('Simpan'));
      expect(
        find.text(
          'Kabar ini sudah terbit. Perubahannya langsung terlihat oleh anggota, tetapi yang sudah membacanya tidak diberi tahu lagi. '
          'Untuk koreksi penting: Tarik, ubah, lalu Terbitkan lagi.',
        ),
        findsOneWidget,
      );
      await ketuk(tester, _tombolDialog('Simpan'));
      expect(_simpanan(fungsi).single.data['sampaiMs'], kemarin.millisecondsSinceEpoch);
    });
  });

  group('kelas sasaran yang sudah tidak ada di program (A-217)', () {
    Kabar untukKelas(List<String> kelas) => Kabar(
      id: 'kelas',
      programId: idProgramContoh,
      judul: 'Info kelas',
      mulai: DateTime.utc(2027, 3, 25),
      sasaran: SasaranKabar(peran: const ['peserta'], kelas: kelas),
    );

    testWidgets('Simpan ditahan sampai kelasnya dilepas; sasarannya tidak diam-diam menjadi semua kelas', (tester) async {
      final fungsi = await _pasang(tester, fungsi: _fungsiKabar(), kabar: [untukKelas(['C'])]);
      await ketuk(tester, find.text('Info kelas'));
      final hilang = find.widgetWithText(FilterChip, 'Kelas C (sudah dihapus)');
      expect(tester.widget<FilterChip>(hilang).selected, isTrue);
      await ketuk(tester, find.text('Simpan'));
      expect(find.text('Kabar belum bisa disimpan. Kelas C sudah tidak ada di program ini. Lepas centangnya, lalu pilih sasaran lagi.'), findsOneWidget);
      expect(fungsi.panggilan, isEmpty);
      await tutupPesan(tester);
      await ketuk(tester, hilang);
      expect(hilang, findsNothing);
      await ketuk(tester, find.widgetWithText(FilterChip, 'Kelas A'));
      await ketuk(tester, find.text('Simpan'));
      expect(_simpanan(fungsi).single.data['sasaran'], {'peran': ['peserta'], 'kelas': ['A']});
    });

    testWidgets('Terbitkan tanpa mengubah apa pun juga ditahan: tidak ada anggota yang akan menerimanya (A-203)', (tester) async {
      final fungsi = await _pasang(tester, fungsi: _fungsiKabar(), kabar: [untukKelas(['C'])]);
      await ketuk(tester, find.text('Info kelas'));
      await ketuk(tester, find.text('Terbitkan'));
      expect(find.text('Kabar belum bisa disimpan. Kelas C sudah tidak ada di program ini. Lepas centangnya, lalu pilih sasaran lagi.'), findsOneWidget);
      expect(find.text('Terbitkan kabar?'), findsNothing);
      expect(fungsi.panggilan, isEmpty);
    });

    testWidgets('beberapa kelas hilang, dan programnya sudah tidak punya kelas sama sekali: semuanya tetap tampil', (tester) async {
      await _pasang(tester, fungsi: _fungsiKabar(), program: programUbah(id: idProgramContoh, timpa: {'kelas': <String>[]}), kabar: [untukKelas(['C', 'D'])]);
      await ketuk(tester, find.text('Info kelas'));
      expect(find.widgetWithText(FilterChip, 'Kelas C (sudah dihapus)'), findsOneWidget);
      await ketuk(tester, find.text('Simpan'));
      expect(find.textContaining('Kelas C, D sudah tidak ada di program ini.'), findsWidgets);
    });
  });

  group('kabar yang sama diubah admin lain (A-217)', () {
    Kabar libur({String judul = 'Jadwal libur', String isi = 'Libur 1 Januari.', StatusKabar status = StatusKabar.draf, DateTime? diperbarui}) => Kabar(
      id: 'libur',
      programId: idProgramContoh,
      judul: judul,
      isi: isi,
      mulai: DateTime.utc(2027, 3, 25),
      status: status,
      terbitPada: status == StatusKabar.draf ? null : DateTime.utc(2027, 3, 26),
      diperbarui: diperbarui ?? DateTime.utc(2027, 3, 25),
    );
    const isiLain = 'Libur 1 sampai 3 Januari.';
    const bentrok = 'Kabar ini baru diubah admin lain. Kalau kamu menyimpan, perubahannya tertimpa.';
    const diperbarui = 'Kabar ini baru diperbarui admin lain. Isian di bawah sudah versi terbarunya.';
    const dihapus = 'Kabar ini sudah dihapus admin lain. Kalau kamu menekan Simpan, kabar ini dibuat lagi sebagai draf.';
    final judul = find.widgetWithText(TextField, 'Judul');
    final isiKabar = find.widgetWithText(TextField, 'Isi kabar');

    Future<({FakeFungsiBimbel fungsi, FakeRepoBimbel repo})> buka(WidgetTester tester, {FakeFungsiBimbel? fungsi, StatusKabar status = StatusKabar.draf}) async {
      final h = await _pasangRepo(tester, fungsi: fungsi ?? _fungsiKabar(), kabar: [libur(status: status)]);
      await ketuk(tester, find.text('Jadwal libur'));
      return h;
    }

    Future<void> datang(WidgetTester tester, FakeRepoBimbel repo, List<Kabar> kabar) async {
      repo.isiKabarProgramAdmin(idProgramContoh, kabar);
      await tester.pumpAndSettle();
    }

    testWidgets('ada isian yang belum disimpan: diberi tahu, dan Simpan bertanya sebelum menimpa', (tester) async {
      final h = await buka(tester);
      await isi(tester, judul, 'Jadwal libur bersama');
      await datang(tester, h.repo, [libur(isi: isiLain)]);
      expect(find.text(bentrok), findsOneWidget);
      expect(_isiKolom(tester, judul), 'Jadwal libur bersama');
      expect(_isiKolom(tester, isiKabar), 'Libur 1 Januari.');
      await ketuk(tester, find.text('Simpan'));
      expect(find.text('Timpa perubahan admin lain?'), findsOneWidget);
      await ketuk(tester, _tombolDialog('Batal'));
      expect(h.fungsi.panggilan, isEmpty);
      await ketuk(tester, find.text('Terbitkan'));
      expect(find.text('Timpa perubahan admin lain?'), findsOneWidget);
      await ketuk(tester, _tombolDialog('Batal'));
      expect(h.fungsi.panggilan, isEmpty);
      await ketuk(tester, find.text('Simpan'));
      await ketuk(tester, _tombolDialog('Timpa'));
      expect(_simpanan(h.fungsi).single.data['isi'], 'Libur 1 Januari.');
      expect(find.text(bentrok), findsNothing);
      await datang(tester, h.repo, [libur(judul: 'Jadwal libur bersama')]);
      expect(find.text(bentrok), findsNothing, reason: 'simpanan sendiri yang kembali');
      expect(find.text(diperbarui), findsNothing);
    });

    testWidgets('Muat versi terbaru membuang isian sendiri sesudah bertanya', (tester) async {
      final h = await buka(tester);
      await isi(tester, judul, 'Jadwal libur bersama');
      await datang(tester, h.repo, [libur(isi: isiLain)]);
      await ketuk(tester, find.text('Muat versi terbaru'));
      expect(find.text('Buang perubahan?'), findsOneWidget);
      await ketuk(tester, _tombolDialog('Batal'));
      expect(_isiKolom(tester, judul), 'Jadwal libur bersama');
      await ketuk(tester, find.text('Muat versi terbaru'));
      await ketuk(tester, _tombolDialog('Buang'));
      expect(find.text(bentrok), findsNothing);
      expect(_isiKolom(tester, judul), 'Jadwal libur');
      expect(_isiKolom(tester, isiKabar), isiLain);
      await ketuk(tester, find.text('Daftar kabar'));
      expect(find.byType(AlertDialog), findsNothing, reason: 'tidak ada perubahan yang tersisa');
    });

    testWidgets('tanpa isian yang belum disimpan: isiannya ikut versi terbaru dan diberi tahu, sampai admin mengubah sesuatu', (tester) async {
      final h = await buka(tester);
      await datang(tester, h.repo, [libur(isi: isiLain)]);
      expect(find.text(diperbarui), findsOneWidget);
      expect(find.text(bentrok), findsNothing);
      expect(_isiKolom(tester, isiKabar), isiLain);
      await isi(tester, judul, 'Jadwal libur bersama');
      expect(find.text(diperbarui), findsNothing);
      await ketuk(tester, find.text('Simpan'));
      expect(_simpanan(h.fungsi).single.data['isi'], isiLain);
    });

    testWidgets('hanya status atau stempel yang berubah: tidak ada pemberitahuan', (tester) async {
      final h = await buka(tester);
      await isi(tester, judul, 'Jadwal libur bersama');
      await datang(tester, h.repo, [libur(status: StatusKabar.terbit, diperbarui: DateTime.utc(2027, 3, 26))]);
      expect(find.text('Terbit'), findsOneWidget);
      expect(find.text(bentrok), findsNothing);
      expect(find.text(diperbarui), findsNothing);
    });

    testWidgets('disimpan lalu dibangun ulang sebelum dokumen barunya tiba: isian yang baru disimpan tidak diganti teks lama', (tester) async {
      final h = await buka(tester);
      await isi(tester, isiKabar, 'Libur 2 Januari.\n');
      await ketuk(tester, find.text('Simpan'));
      await datang(tester, h.repo, [libur(diperbarui: DateTime.utc(2027, 3, 25, 1))]);
      expect(_isiKolom(tester, isiKabar), 'Libur 2 Januari.\n');
      expect(find.text(diperbarui), findsNothing);
      await datang(tester, h.repo, [libur(isi: 'Libur 2 Januari.')]);
      expect(find.text(bentrok), findsNothing);
      expect(find.text(diperbarui), findsNothing);
    });

    testWidgets('berubah selagi menyimpan: diberi tahu, lalu hilang begitu simpanan sendiri yang tersimpan', (tester) async {
      final fungsi = _fungsiKabar();
      final h = await buka(tester, fungsi: fungsi);
      await isi(tester, judul, 'Jadwal libur bersama');
      final jawab = fungsi.tahan(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarSimpan);
      await tester.ensureVisible(_tombol('Simpan'));
      await tester.tap(_tombol('Simpan'));
      await tester.pump();
      h.repo.isiKabarProgramAdmin(idProgramContoh, [libur(isi: isiLain)]);
      await tester.pump();
      await tester.pump();
      expect(_isiKolom(tester, judul), 'Jadwal libur bersama', reason: 'isian tidak diganti selagi menyimpan');
      jawab.complete({'dibuat': false});
      await tester.pumpAndSettle();
      expect(find.text(bentrok), findsOneWidget, reason: 'simpanan admin lain datang di tengah simpanan sendiri');
      await datang(tester, h.repo, [libur(judul: 'Jadwal libur bersama')]);
      expect(find.text(bentrok), findsNothing);
    });

    testWidgets('jawaban Simpan hilang lalu admin mengetik lagi: simpanannya sendiri tidak disebut perubahan admin lain', (tester) async {
      final fungsi = _fungsiKabar()
        ..aturGalat(
          Kontrak.callableKelolaKabar,
          const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau),
          aksi: Kontrak.aksiKelolaKabarSimpan,
        );
      final h = await buka(tester, fungsi: fungsi);
      await isi(tester, judul, 'Jadwal libur bersama');
      await ketuk(tester, find.text('Simpan'));
      await isi(tester, isiKabar, 'Libur 1 dan 2 Januari.');
      await datang(tester, h.repo, [libur(judul: 'Jadwal libur bersama')]);
      expect(find.text(bentrok), findsNothing);
      expect(_isiKolom(tester, isiKabar), 'Libur 1 dan 2 Januari.');
      await datang(tester, h.repo, [libur(judul: 'Jadwal libur bersama', isi: isiLain)]);
      expect(find.text(bentrok), findsOneWidget, reason: 'admin lain mengubahnya sesudah itu');
    });

    testWidgets('dihapus admin lain: isian tetap, dan diberi tahu bahwa Simpan membuatnya lagi', (tester) async {
      final h = await buka(tester);
      await datang(tester, h.repo, [libur(isi: isiLain)]);
      await datang(tester, h.repo, const []);
      expect(find.text(dihapus), findsOneWidget);
      expect(_isiKolom(tester, isiKabar), isiLain, reason: 'bukan versi saat editornya dibuka');
      await datang(tester, h.repo, [libur(isi: isiLain)]);
      expect(find.text(dihapus), findsNothing);
    });
  });

  group('kabar seminar (A-217)', () {
    ProgramBimbel seminar() => programContoh(nama: 'seminar lama dengan kuota besar', id: idProgramContoh);
    const semuaPeserta = 'Kabar ini untuk semua peserta yang diterima.';
    const yangHadir = 'Formulir ini untuk peserta yang sudah tercatat hadir.';

    testWidgets('tanpa pilihan peran dan kelas; terkirim untuk semua peserta yang diterima', (tester) async {
      final fungsi = await _pasang(tester, fungsi: _fungsiKabar(), program: seminar());
      await ketuk(tester, find.text('Buat kabar'));
      expect(find.text(semuaPeserta), findsOneWidget);
      expect(find.byType(FilterChip), findsNothing);
      expect(find.textContaining('Filter kelas'), findsNothing);
      await isi(tester, find.widgetWithText(TextField, 'Judul'), 'Parkir di lapangan');
      await ketuk(tester, find.text('Terbitkan'));
      expect(find.textContaining('Kabar ini tampil di lonceng semua peserta yang diterima mulai waktu mulainya.'), findsOneWidget);
      await ketuk(tester, _tombolDialog('Terbitkan'));
      expect(_simpanan(fungsi).single.data['sasaran'], {'peran': <String>[], 'kelas': <String>[]});
    });

    testWidgets('survei sertifikat: ditulis hanya untuk yang tercatat hadir', (tester) async {
      await _pasang(tester, fungsi: _fungsiKabar(), program: seminar());
      await ketuk(tester, find.text('Buat kabar'));
      await ketuk(tester, find.text('Pakai templat survei'));
      await ketuk(tester, find.text('Survei seminar'));
      await _tutupPesan(tester);
      expect(find.text(yangHadir), findsOneWidget);
      expect(find.text(semuaPeserta), findsNothing);
      expect(find.text('Hanya tampil untuk peserta yang sudah tercatat hadir, dan wajib diisi sebelum sertifikatnya dibuka.'), findsOneWidget);
      await ketuk(tester, find.text('Terbitkan'));
      expect(find.textContaining('Kabar ini tampil di lonceng peserta yang sudah tercatat hadir mulai waktu mulainya'), findsOneWidget);
      await ketuk(tester, _tombolDialog('Batal'));
      await ketuk(tester, find.text(_sertifikat));
      expect(find.text(semuaPeserta), findsOneWidget);
    });

    testWidgets('daftar kabar: survei sertifikat ditulis untuk peserta yang hadir, kabar lain dan survei bimbel tetap', (tester) async {
      final info = Kabar(id: 'info', programId: idProgramContoh, judul: 'Info parkir', mulai: DateTime.utc(2027, 3, 25));
      await _pasang(tester, program: seminar(), kabar: [_survei(), info]);
      Finder baris(String id, String teks) => find.descendant(of: find.byKey(ValueKey('kabar-admin-$id')), matching: find.textContaining(teks));
      expect(baris('survei', 'Peserta yang hadir · 3 jawaban · Syarat sertifikat'), findsOneWidget);
      expect(baris('info', 'Semua anggota'), findsOneWidget);
      await _pasang(tester, kabar: [_survei()]);
      expect(baris('survei', 'Semua anggota · 3 jawaban · Syarat sertifikat'), findsOneWidget);
    });

    testWidgets('kabar lama untuk tentor: Terbitkan langsung menulis sasaran yang benar', (tester) async {
      final lama = Kabar(
        id: 'lama',
        programId: idProgramContoh,
        judul: 'Info pembicara',
        mulai: DateTime.utc(2027, 3, 25),
        sasaran: const SasaranKabar(peran: ['tentor']),
      );
      final fungsi = await _pasang(tester, fungsi: _fungsiKabar(), program: seminar(), kabar: [lama]);
      await ketuk(tester, find.text('Info pembicara'));
      await ketuk(tester, find.text('Terbitkan'));
      await ketuk(tester, _tombolDialog('Terbitkan'));
      expect(fungsi.kunciPanggilan, ['${Kontrak.callableKelolaKabar}.simpan', '${Kontrak.callableKelolaKabar}.terbit']);
      expect(_simpanan(fungsi).single.data['sasaran'], {'peran': <String>[], 'kelas': <String>[]});
    });

    testWidgets('kabar lama untuk peserta tidak dianggap berubah; bimbel tetap punya pilihan peran', (tester) async {
      Kabar untuk(List<String> peran) =>
          Kabar(id: 'k', programId: idProgramContoh, judul: 'Info lama', mulai: DateTime.utc(2027, 3, 25), sasaran: SasaranKabar(peran: peran));
      await _pasang(tester, fungsi: _fungsiKabar(), program: seminar(), kabar: [untuk(['peserta'])]);
      await ketuk(tester, find.text('Info lama'));
      await ketuk(tester, find.text('Daftar kabar'));
      expect(find.text('Buang perubahan?'), findsNothing);
      await _pasang(tester, fungsi: _fungsiKabar(), kabar: [untuk(['tentor'])]);
      await ketuk(tester, find.text('Info lama'));
      expect(tester.widget<FilterChip>(find.widgetWithText(FilterChip, 'Tentor')).selected, isTrue);
      await ketuk(tester, find.text('Daftar kabar'));
      expect(find.text('Buang perubahan?'), findsNothing);
    });
  });

  group('peringatan survei sertifikat (A-217)', () {
    const berbatas =
        'Orang yang belum mengisi sampai waktu selesai tidak bisa membuka sertifikatnya sampai waktu ini diperpanjang. '
        'Sebaiknya kosongkan waktu selesai untuk survei sertifikat.';
    const sudahTerbuka = 'Sertifikat program ini sudah bisa dibuka. Orang yang sudah membukanya tidak akan diminta mengisi survei ini.';
    Kabar survei({DateTime? sampai, StatusKabar status = StatusKabar.draf}) => Kabar(
      id: 'survei',
      programId: idProgramContoh,
      judul: 'Survei akhir',
      jenis: JenisKabar.formulir,
      mulai: DateTime.utc(2027, 3, 25),
      sampai: sampai,
      status: status,
      formulir: const FormulirKabar(pertanyaan: [PertanyaanKabar(id: 'p1', label: 'Kesan')], syaratSertifikat: true),
    );

    testWidgets('waktu selesai: diperingatkan hanya bila menjadi syarat sertifikat, dan tidak menahan Simpan', (tester) async {
      final fungsi = await _pasang(tester, fungsi: _fungsiKabar(), kabar: [survei(sampai: DateTime.utc(2027, 4, 30))]);
      await ketuk(tester, find.text('Survei akhir'));
      expect(find.text(berbatas), findsOneWidget);
      await ketuk(tester, find.text('Simpan'));
      expect(_simpanan(fungsi), hasLength(1));
      await ketuk(tester, find.text(_sertifikat));
      expect(find.text(berbatas), findsNothing);
      await ketuk(tester, find.text(_sertifikat));
      expect(find.text(berbatas), findsOneWidget);
      await ketuk(tester, find.byTooltip('Kosongkan Selesai'));
      expect(find.text(berbatas), findsNothing);
    });

    testWidgets('sertifikat sudah terbuka: diberi tahu selama surveinya belum terbit', (tester) async {
      final terbuka = programUbah(id: idProgramContoh, timpa: {
        'sertifikat': {'templatNomor': '{n}/KK/2027', 'terbuka': true},
      });
      final tertutup = programUbah(id: idProgramContoh, timpa: {
        'sertifikat': {'templatNomor': '{n}/KK/2027', 'terbuka': false},
      });
      for (final (program, status, tampil) in [
        (terbuka, StatusKabar.draf, true),
        (terbuka, StatusKabar.terbit, false),
        (tertutup, StatusKabar.draf, false),
      ]) {
        await _pasang(tester, fungsi: _fungsiKabar(), program: program, kabar: [survei(status: status)]);
        await ketuk(tester, find.text('Survei akhir'));
        expect(find.text(sudahTerbuka), tampil ? findsOneWidget : findsNothing, reason: '${status.label} $tampil');
        if (tampil) {
          await ketuk(tester, find.text(_sertifikat));
          expect(find.text(sudahTerbuka), findsNothing);
        }
      }
    });
  });
}
