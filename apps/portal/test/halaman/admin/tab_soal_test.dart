import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/model.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/halaman/admin/tab_soal.dart';
import 'package:portal/tema.dart' show buatTema;
import 'package:portal/widget/kotak_nomor.dart';
import 'package:portal/widget/umum.dart' show Kosong;

import '../../bimbel/bantu/bantu_telusur.dart' show paragraf;
import '../../bimbel/bantu/fixture_bimbel.dart' show muatFontPortal;
import '../../bimbel/rute/bantu_rute.dart';
import 'bantu_tryout.dart';

// Tab "Subtes & soal" tryout: di ponsel, subtes tampil sebagai strip chip (jumlah soal/target, ikon bila target belum
// terpenuhi) dan daftar lengkap dibuka lewat "Kelola subtes", supaya soal langsung terlihat. Layar lebar tetap dua kolom.

final _ujian = _buatUjian();

Ujian _buatUjian({bool terbit = false, bool ditutup = false, DateTime? skorDihitung, Map<String, int> jumlahSoal = const {'pu': 1, 'pk': 1}}) => Ujian(
  id: 'u1',
  judul: 'Tryout Contoh',
  terbit: terbit,
  buka: DateTime.utc(2020, 5, 1),
  tutup: DateTime.utc(ditutup ? 2021 : 2090, 5, 2),
  skorDihitung: skorDihitung,
  subtes: const [
    Subtes(id: 'pu', nama: 'Penalaran Umum', singkatan: 'PU', durasiDetik: 1800, targetSoal: 1),
    Subtes(id: 'pk', nama: 'Pengetahuan Kuantitatif', singkatan: 'PK', durasiDetik: 1200, targetSoal: 20),
  ],
  jumlahSoal: jumlahSoal,
);

Soal _soal(String id, String subtes, String teks, {String pembahasan = ''}) => Soal(
  id: id,
  subtesId: subtes,
  urutan: 1,
  tipe: TipeSoal.pg,
  teks: teks,
  opsi: const [Opsi('a', '3'), Opsi('b', '4')],
  kunciPg: 'b',
  pembahasan: pembahasan,
);

class _RepoGagal extends RepoTryoutPalsu {
  _RepoGagal(super.soal, {super.ujian});

  bool gagal = true;

  @override
  Stream<List<Soal>> pantauSoal(String ujianId) => gagal ? Stream.error(Exception('permission-denied')) : super.pantauSoal(ujianId);
}

/// Router terakhir yang dipasang [_pasang].
late GoRouter _router;

/// Tryout yang tampil di tab yang dipasang [_pasang]; diubah untuk meniru simpanan admin lain.
late ValueNotifier<Ujian> _tampil;

Future<void> _pasang(WidgetTester tester, {RepoTryoutPalsu? repo, Ujian? ujian, double lebar = 390, double tinggi = 844, double skala = 1.0, ThemeData? tema}) async {
  aturLayar(tester, lebar, tinggi);
  final r = repo ?? RepoTryoutPalsu([_soal('s-pu', 'pu', 'Soal penalaran umum'), _soal('s-pk', 'pk', 'Soal kuantitatif')], ujian: _ujian);
  addTearDown(r.tutup);
  _tampil = ValueNotifier(ujian ?? _ujian);
  addTearDown(_tampil.dispose);
  _router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => Scaffold(body: ValueListenableBuilder(valueListenable: _tampil, builder: (_, u, _) => TabSoal(ujian: u))),
      ),
      GoRoute(path: '/admin/ujian/:id/soal/:soal', builder: (context, state) => Scaffold(body: Text('editor ${state.pathParameters['soal']}'))),
    ],
  );
  addTearDown(_router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      retry: (_, _) => null,
      overrides: [repoProvider.overrideWithValue(r)],
      child: MaterialApp.router(theme: tema, builder: skalaBuilder(skala), routerConfig: _router),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _chip(String id) => find.byKey(ValueKey('chip-subtes-$id'));

/// Buka dialog "Tambah subtes" dari daftar subtes lengkap di ponsel.
Future<void> _bukaTambahSubtes(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Kelola subtes'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Tambah'));
  await tester.pumpAndSettle();
  expect(find.text('Tambah subtes'), findsOneWidget);
}

Finder _kolom(String label) => find.widgetWithText(TextFormField, label);

void main() {
  setUpAll(muatFontPortal);

  testWidgets('ponsel: strip chip subtes, soal subtes pertama langsung terlihat', (tester) async {
    await _pasang(tester);
    expect(find.text('PU 1/1'), findsOneWidget);
    expect(find.text('PK 1/20'), findsOneWidget);
    expect(tester.widget<ChoiceChip>(_chip('pu')).avatar, isNull, reason: 'target terpenuhi');
    expect(tester.widget<ChoiceChip>(_chip('pk')).avatar, isNotNull, reason: 'target belum terpenuhi');
    expect(tester.widget<ChoiceChip>(_chip('pu')).selected, isTrue);
    expect(find.text('2 soal · 50 menit'), findsOneWidget);
    expect(find.textContaining('Soal penalaran umum'), findsOneWidget);
    // Daftar subtes lengkap tidak memakan layar ponsel.
    expect(find.byTooltip('Aksi subtes'), findsNothing);

    await tester.tap(_chip('pk'));
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceChip>(_chip('pk')).selected, isTrue);
    expect(find.textContaining('Soal kuantitatif'), findsOneWidget);
    expect(find.textContaining('Soal penalaran umum'), findsNothing);
  });

  testWidgets('ponsel: Kelola subtes membuka daftar lengkap; memilih subtes menutup lembar', (tester) async {
    await _pasang(tester);
    await tester.tap(find.byTooltip('Kelola subtes'));
    await tester.pumpAndSettle();
    expect(find.text('Subtes'), findsOneWidget);
    expect(find.text('Tambah'), findsOneWidget);
    expect(find.byTooltip('Aksi subtes'), findsNWidgets(2));
    expect(find.text('Pengetahuan Kuantitatif (PK)'), findsOneWidget);

    await tester.tap(find.text('Pengetahuan Kuantitatif (PK)'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Aksi subtes'), findsNothing, reason: 'lembar tertutup');
    expect(tester.widget<ChoiceChip>(_chip('pk')).selected, isTrue);
    expect(find.textContaining('Soal kuantitatif'), findsOneWidget);
  });

  testWidgets('bacaan lama tanpa judul tetap bernama di kartunya dan di soal pemakainya (A-227)', (tester) async {
    final soal = Soal(
      id: 's-pu',
      subtesId: 'pu',
      urutan: 1,
      tipe: TipeSoal.pg,
      stimulusId: 'b1',
      teks: 'Soal penalaran umum',
      opsi: const [Opsi('a', '3'), Opsi('b', '4')],
      kunciPg: 'b',
    );
    final repo = RepoTryoutPalsu([soal], ujian: _ujian)..stimulus = const [Stimulus(id: 'b1', subtesId: 'pu', judul: ' ', teks: 'Isi bacaan.')];
    await _pasang(tester, repo: repo);
    expect(find.text('Bacaan tanpa judul'), findsOneWidget);
    expect(find.text('Bacaan: Bacaan tanpa judul', skipOffstage: false), findsOneWidget);
  });

  testWidgets('layar lebar: daftar subtes di samping, tanpa strip chip', (tester) async {
    await _pasang(tester, lebar: 1280, tinggi: 800);
    expect(_chip('pu'), findsNothing);
    expect(find.byTooltip('Kelola subtes'), findsNothing);
    expect(find.byTooltip('Aksi subtes'), findsNWidgets(2));
    expect(find.text('2 soal · 50 menit'), findsOneWidget);
  });

  group('dialog subtes', () {
    final durasi = find.widgetWithText(TextFormField, 'Durasi (menit)');
    final target = find.widgetWithText(TextFormField, 'Target jumlah soal');
    Future<void> simpan(WidgetTester tester) async {
      await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
      await tester.pumpAndSettle();
    }

    testWidgets('durasi dan target yang tidak masuk akal ditolak dengan alasannya', (tester) async {
      final repo = RepoTryoutPalsu(const [], ujian: _ujian);
      await _pasang(tester, repo: repo, lebar: 1280);
      await tester.tap(find.text('Tambah'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextFormField, 'Nama subtes'), 'Literasi');
      for (final (menit, soal) in [('1.000', '-3'), ('0,001', '201'), ('Infinity', '')]) {
        await tester.enterText(durasi, menit);
        await tester.enterText(target, soal);
        await simpan(tester);
        expect(tester.takeException(), isNull, reason: menit);
        expect(find.text('Isi 1 sampai 240 menit, misalnya 42,5.'), findsOneWidget, reason: menit);
        expect(find.text('Isi angka 0 sampai 200.'), findsOneWidget, reason: soal);
      }
      expect(tester.getTopLeft(durasi).dy, tester.getTopLeft(target).dy);
      expect(repo.subtesDisimpan, isEmpty);

      await tester.enterText(durasi, '42.5');
      await tester.enterText(target, '0');
      await simpan(tester);
      final baru = repo.subtesDisimpan.single.last;
      expect((baru.nama, baru.durasiDetik, baru.targetSoal), ('Literasi', 2550, 0));
    });

    testWidgets('durasi lama yang tidak bulat bisa disimpan ulang tanpa berubah', (tester) async {
      final lama = Ujian(
        id: 'u1',
        judul: 'Tryout Contoh',
        terbit: false,
        buka: DateTime.utc(2027, 5, 1),
        tutup: DateTime.utc(2027, 5, 2),
        subtes: const [Subtes(id: 'pu', nama: 'Penalaran Umum', durasiDetik: 2555)],
      );
      final repo = RepoTryoutPalsu(const [], ujian: lama);
      await _pasang(tester, repo: repo, ujian: lama, lebar: 1280);
      await tester.tap(find.byTooltip('Aksi subtes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ubah'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.descendant(of: durasi, matching: find.byType(TextField))).controller!.text, '42,58');
      await simpan(tester);
      expect(repo.subtesDisimpan.single.single.durasiDetik, 2555);
    });
  });

  testWidgets('galat memuat soal: pesan ramah dan Coba lagi', (tester) async {
    final repo = _RepoGagal([_soal('s-pu', 'pu', 'Soal penalaran umum')], ujian: _ujian);
    await _pasang(tester, repo: repo);
    expect(find.textContaining('Exception'), findsNothing);
    expect(find.text('Coba lagi'), findsOneWidget);
    repo.gagal = false;
    await tester.tap(find.text('Coba lagi'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Soal penalaran umum'), findsOneWidget);
  });

  testWidgets('kotak nomor: tanpa pembahasan dan asal bank ditandai; ketuk membuka editor soal', (tester) async {
    final semantik = tester.ensureSemantics();
    final repo = RepoTryoutPalsu([_soal('s-pu', 'pu', 'Soal satu'), _soal('b-x', 'pu', 'Soal dua', pembahasan: 'Ada.'), _soal('s-pk', 'pk', 'Lain')], ujian: _ujian);
    await _pasang(tester, repo: repo);
    expect(find.byType(KotakNomor), findsNWidgets(2), reason: 'hanya soal subtes terpilih');
    expect(find.bySemanticsLabel('Soal 1, tanpa pembahasan'), findsOneWidget);
    expect(find.bySemanticsLabel('Soal 2, ada pembahasan, dari bank soal'), findsOneWidget);
    expect(find.text('Dari bank soal'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('nomor-b-x')));
    await tester.pumpAndSettle();
    expect(find.text('editor b-x'), findsOneWidget);
    semantik.dispose();
  });

  testWidgets('tryout terbit: peringatan di atas daftar dan di konfirmasi hapus; draf tidak', (tester) async {
    Future<void> bukaHapus() async {
      await tester.ensureVisible(find.byTooltip('Aksi soal').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Aksi soal').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hapus'));
      await tester.pumpAndSettle();
    }

    final terbit = _buatUjian(terbit: true);
    await _pasang(tester, ujian: terbit, repo: RepoTryoutPalsu([_soal('s-pu', 'pu', 'Soal satu')], ujian: terbit), lebar: 1280, tinggi: 800);
    expect(find.text('Tryout ini sudah terbit'), findsOneWidget);
    await bukaHapus();
    expect(
      find.text(
        'Tryout ini sudah terbit. Soal yang dihapus tidak ikut dinilai saat skor dihitung. '
        'Peserta yang sedang mengerjakan masih melihatnya sampai halamannya dimuat ulang. Soal ini akan dihapus permanen.',
      ),
      findsOneWidget,
    );

    final selesai = _buatUjian(terbit: true, ditutup: true, skorDihitung: DateTime.utc(2021, 5, 3));
    await _pasang(tester, ujian: selesai, repo: RepoTryoutPalsu([_soal('s-pu', 'pu', 'Soal satu')], ujian: selesai), lebar: 1280, tinggi: 800);
    expect(find.text('Tryout ini sudah ditutup'), findsOneWidget);
    expect(find.textContaining('Soal tambahan dihitung tidak dijawab bagi semua peserta'), findsOneWidget);
    expect(find.textContaining('tekan "Hitung ulang skor" di tab Hasil'), findsOneWidget);
    expect(find.textContaining('sedang mengerjakan'), findsNothing);

    await _pasang(tester, lebar: 1280, tinggi: 800);
    expect(find.text('Tryout ini sudah terbit'), findsNothing);
    await bukaHapus();
    expect(find.text('Soal ini akan dihapus permanen.'), findsOneWidget);
  });

  // Tindakan di menu subtes pertama (layar lebar).
  Future<void> aksiSubtes(WidgetTester tester, String nama) async {
    await tester.tap(find.byTooltip('Aksi subtes').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(nama));
    await tester.pumpAndSettle();
  }

  Future<void> jawab(WidgetTester tester, String tombol) async {
    await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text(tombol)));
    await tester.pumpAndSettle();
  }

  group('mengubah subtes tryout yang sudah terbit (A-224)', () {
    final tanya = find.text('Ubah subtes tryout yang sudah terbit?');
    final buka = _buatUjian(terbit: true);

    testWidgets('menambah subtes: akibatnya disebut dulu, dan Batal tidak menulis apa pun', (tester) async {
      for (final (tombol, tersimpan) in [('Batal', 0), ('Simpan', 1)]) {
        final repo = RepoTryoutPalsu(const [], ujian: buka);
        await _pasang(tester, ujian: buka, repo: repo, lebar: 1280, tinggi: 800);
        await tester.tap(find.text('Tambah'));
        await tester.pumpAndSettle();
        await tester.enterText(_kolom('Nama subtes'), 'Subtes Susulan');
        await jawab(tester, 'Simpan');
        expect(tanya, findsOneWidget);
        expect(find.textContaining('Peserta yang sudah selesai harus membuka tryout ini lagi'), findsOneWidget);
        expect(repo.subtesDisimpan, isEmpty);
        await jawab(tester, tombol);
        expect(tanya, findsNothing);
        expect(repo.subtesDisimpan, hasLength(tersimpan));
      }
    });

    testWidgets('memindah subtes dan mengubah durasinya bertanya; mengganti namanya tidak', (tester) async {
      final repo = RepoTryoutPalsu(const [], ujian: buka);
      await _pasang(tester, ujian: buka, repo: repo, lebar: 1280, tinggi: 800);
      await aksiSubtes(tester, 'Pindah ke bawah');
      expect(find.textContaining('Urutan baru langsung berlaku.'), findsOneWidget);
      await jawab(tester, 'Batal');
      expect(repo.subtesDisimpan, isEmpty);
      await aksiSubtes(tester, 'Pindah ke bawah');
      await jawab(tester, 'Simpan');
      expect([for (final s in repo.subtesDisimpan.single) s.id], ['pk', 'pu']);

      await aksiSubtes(tester, 'Ubah');
      await tester.enterText(_kolom('Durasi (menit)'), '35');
      await jawab(tester, 'Simpan');
      expect(find.textContaining('Durasi baru hanya berlaku bagi peserta yang belum memulai subtes ini.'), findsOneWidget);
      await jawab(tester, 'Simpan');
      expect(repo.subtesDisimpan.last.first.durasiDetik, 2100);

      await aksiSubtes(tester, 'Ubah');
      await tester.enterText(_kolom('Nama subtes'), 'Penalaran');
      await jawab(tester, 'Simpan');
      expect(tanya, findsNothing);
      expect(repo.subtesDisimpan.last.first.nama, 'Penalaran');
    });

    testWidgets('subtes yang diubah admin lain selagi pertanyaannya terbuka tidak tertimpa urutan lama', (tester) async {
      Ujian dengan(List<Subtes> subtes) => Ujian(id: buka.id, judul: buka.judul, terbit: true, buka: buka.buka, tutup: buka.tutup, subtes: subtes);
      final [pu, pk] = buka.subtes;
      const susulan = Subtes(id: 'sus', nama: 'Subtes Susulan', durasiDetik: 600);
      final puBaru = Subtes(id: 'pu', nama: pu.nama, singkatan: pu.singkatan, durasiDetik: 2400);
      for (final (kini, hasil) in [
        ([puBaru, pk, susulan], ['pk', 'pu', 'sus']),
        // Subtesnya sudah di tepi, atau sudah dihapus: tidak ada yang perlu dipindah.
        ([pk, puBaru], null),
        ([pk, susulan], null),
      ]) {
        final repo = RepoTryoutPalsu(const [], ujian: buka);
        await _pasang(tester, ujian: buka, repo: repo, lebar: 1280, tinggi: 800);
        await aksiSubtes(tester, 'Pindah ke bawah');
        _tampil.value = dengan(kini);
        await tester.pumpAndSettle();
        await jawab(tester, 'Simpan');
        final ditulis = repo.subtesDisimpan.firstOrNull;
        expect(ditulis?.map((s) => s.id).toList(), hasil);
        if (ditulis != null) expect(ditulis[1].durasiDetik, 2400, reason: 'durasi yang baru diubah admin lain');
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('tryout draf: langsung tersimpan', (tester) async {
      final repo = RepoTryoutPalsu(const [], ujian: _ujian);
      await _pasang(tester, repo: repo, lebar: 1280, tinggi: 800);
      await aksiSubtes(tester, 'Pindah ke bawah');
      expect(tanya, findsNothing);
      expect(repo.subtesDisimpan, hasLength(1));
    });
  });

  group('menghapus subtes tanpa soal (A-224)', () {
    final ujian = _buatUjian(jumlahSoal: const {'pk': 1});
    const bacaan = [
      Stimulus(id: 'b1', subtesId: 'pu', judul: 'Bacaan satu'),
      Stimulus(id: 'b2', subtesId: 'pk', judul: 'Bacaan subtes lain'),
      Stimulus(id: 'b3', subtesId: 'pu', judul: 'Bacaan dua'),
    ];

    Future<RepoTryoutPalsu> hapus(WidgetTester tester, List<Stimulus>? stimulus) async {
      final repo = RepoTryoutPalsu(const [], ujian: ujian)..stimulus = stimulus;
      await _pasang(tester, ujian: ujian, repo: repo, lebar: 1280, tinggi: 800);
      await aksiSubtes(tester, 'Hapus');
      return repo;
    }

    testWidgets('bacaan di dalamnya disebut dan ikut terhapus', (tester) async {
      final repo = await hapus(tester, bacaan);
      expect(find.text('Subtes Penalaran Umum dan 2 bacaan di dalamnya akan dihapus permanen.'), findsOneWidget);
      await jawab(tester, 'Hapus');
      final (:sisa, bacaan: dihapus) = repo.subtesDihapus.single;
      expect(sisa, ['pk']);
      expect(dihapus, ['b1', 'b3']);
    });

    testWidgets('tanpa bacaan: kalimatnya tetap', (tester) async {
      final repo = await hapus(tester, bacaan.sublist(1, 2));
      expect(find.text('Subtes Penalaran Umum akan dihapus.'), findsOneWidget);
      await jawab(tester, 'Hapus');
      expect(repo.subtesDihapus.single.bacaan, isEmpty);
    });

    testWidgets('daftar bacaannya belum termuat: tidak ada yang dihapus', (tester) async {
      final repo = await hapus(tester, null);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Daftar bacaan belum termuat. Coba lagi sebentar.'), findsOneWidget);
      expect(repo.subtesDihapus, isEmpty);
      expect(repo.subtesDisimpan, isEmpty);
    });
  });

  testWidgets('tryout tanpa subtes: kartunya tidak menempel di tepi, dan muat di ponsel mendatar (A-224)', (tester) async {
    final kosong = Ujian(id: 'u1', judul: 'Tryout Contoh', terbit: false, buka: DateTime.utc(2027, 5, 1), tutup: DateTime.utc(2027, 5, 2));
    for (final (lebar, tinggi) in const [(390.0, 844.0), (844.0, 300.0)]) {
      await _pasang(tester, ujian: kosong, repo: RepoTryoutPalsu(const [], ujian: kosong), lebar: lebar, tinggi: tinggi, tema: buatTema());
      final kartu = tester.getRect(find.byType(Kosong));
      expect((kartu.left, lebar - kartu.right), (16.0, 16.0));
      expect(kartu.top, tester.getRect(find.byType(Divider)).bottom + 16);
      expect(tester.takeException(), isNull);
    }
  });

  group('dialog subtes di layar pendek dan sempit', () {
    // Papan ketik ponsel menyisakan kurang dari separuh layar; ponsel mendatar juga pendek.
    for (final (nama, lebar, tinggi, papanKetik) in const [('papan ketik terbuka', 360.0, 740.0, 410.0), ('ponsel mendatar', 844.0, 390.0, 0.0)]) {
      testWidgets('$nama: isinya bergulir sampai Target, dan Simpan tetap bisa ditekan', (tester) async {
        final repo = RepoTryoutPalsu([_soal('s-pu', 'pu', 'Soal satu')], ujian: _ujian);
        await _pasang(tester, repo: repo, lebar: lebar, tinggi: tinggi);
        await _bukaTambahSubtes(tester);
        tester.view.viewInsets = FakeViewPadding(bottom: papanKetik);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.enterText(_kolom('Nama subtes'), 'Literasi');
        // Selesaikan dulu gulir otomatis ke kursor; sesudah itu baru penggulirannya milik orang yang mengisi.
        await tester.pumpAndSettle();
        await tester.ensureVisible(_kolom('Target jumlah soal'));
        await tester.pumpAndSettle();
        expect(_kolom('Target jumlah soal').hitTestable(), findsOneWidget);
        await tester.enterText(_kolom('Target jumlah soal'), '25');
        await tester.tap(find.text('Simpan'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final baru = repo.subtesDisimpan.single.last;
        expect((baru.nama, baru.durasiDetik, baru.targetSoal), ('Literasi', 1800, 25));
      });
    }

    for (final (lebar, skala, bersusun) in const [(390.0, 1.0, false), (320.0, 1.0, true), (390.0, 2.0, true)]) {
      testWidgets('lebar $lebar, skala teks $skala: Durasi dan Target ${bersusun ? 'bersusun supaya namanya utuh' : 'bersebelahan'}', (tester) async {
        await _pasang(tester, lebar: lebar, skala: skala);
        await _bukaTambahSubtes(tester);
        final durasi = tester.getRect(_kolom('Durasi (menit)')), target = tester.getRect(_kolom('Target jumlah soal'));
        if (bersusun) {
          expect(target.top, greaterThanOrEqualTo(durasi.bottom));
          expect(target.width, durasi.width);
        } else {
          expect(target.top, durasi.top);
        }
        expect(tester.takeException(), isNull);
      });
    }

    for (final lebar in [320.0, 360.0, 379.0, 380.0, 390.0]) {
      testWidgets('lebar $lebar dengan font portal: nama kolom Durasi dan Target utuh', (tester) async {
        await _pasang(tester, lebar: lebar, tema: buatTema());
        await _bukaTambahSubtes(tester);
        for (final nama in ['Durasi (menit)', 'Target jumlah soal']) {
          expect(paragraf(tester, find.text(nama)).didExceedMaxLines, isFalse, reason: '"$nama" terpotong');
        }
      });
    }
  });

  for (final (lebar, tinggi) in ukuranLayar) {
    for (final skala in skalaTeks) {
      testWidgets('tanpa overflow pada $lebar x $tinggi, skala teks $skala', (tester) async {
        await _pasang(tester, lebar: lebar, tinggi: tinggi, skala: skala);
        expect(tester.takeException(), isNull);
        if (lebar < 1100) {
          await tester.tap(find.byTooltip('Kelola subtes'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
      });
    }
  }
}
