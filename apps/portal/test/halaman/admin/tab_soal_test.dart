import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/model.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/halaman/admin/tab_soal.dart';
import 'package:portal/widget/kotak_nomor.dart';

import '../../bimbel/rute/bantu_rute.dart';
import 'bantu_tryout.dart';

// Tab "Subtes & soal" tryout: di ponsel, subtes tampil sebagai strip chip (jumlah soal/target, ikon bila target belum
// terpenuhi) dan daftar lengkap dibuka lewat "Kelola subtes", supaya soal langsung terlihat. Layar lebar tetap dua kolom.

final _ujian = _buatUjian();

Ujian _buatUjian({bool terbit = false, bool ditutup = false, DateTime? skorDihitung}) => Ujian(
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
  jumlahSoal: const {'pu': 1, 'pk': 1},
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

Future<void> _pasang(WidgetTester tester, {RepoTryoutPalsu? repo, Ujian? ujian, double lebar = 390, double tinggi = 844, double skala = 1.0}) async {
  aturLayar(tester, lebar, tinggi);
  final r = repo ?? RepoTryoutPalsu([_soal('s-pu', 'pu', 'Soal penalaran umum'), _soal('s-pk', 'pk', 'Soal kuantitatif')], ujian: _ujian);
  addTearDown(r.tutup);
  _router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (context, state) => Scaffold(body: TabSoal(ujian: ujian ?? _ujian))),
      GoRoute(path: '/admin/ujian/:id/soal/:soal', builder: (context, state) => Scaffold(body: Text('editor ${state.pathParameters['soal']}'))),
    ],
  );
  addTearDown(_router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      retry: (_, _) => null,
      overrides: [repoProvider.overrideWithValue(r)],
      child: MaterialApp.router(builder: skalaBuilder(skala), routerConfig: _router),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _chip(String id) => find.byKey(ValueKey('chip-subtes-$id'));

void main() {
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
