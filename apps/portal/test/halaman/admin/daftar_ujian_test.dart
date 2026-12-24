import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/model.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/halaman/admin/daftar_ujian.dart';
import 'package:portal/util/template.dart';

import '../../bimbel/rute/bantu_rute.dart';
import 'bantu_tryout.dart';

// Daftar tryout admin: cari judul, chip status berhitungan (Draf, Belum dibuka, Berlangsung, Ditutup) yang memakai aturan
// yang sama dengan label kartu, keadaan kosong-saring, dan galat ramah dengan Coba lagi.

final _sekarang = DateTime.utc(2027, 5, 10, 3);

Ujian _ujian(String id, String judul, {required bool terbit, required DateTime buka, required DateTime tutup}) =>
    Ujian(id: id, judul: judul, terbit: terbit, buka: buka, tutup: tutup);

final _empat = [
  _ujian('u-draf', 'Tryout Draf Akbar', terbit: false, buka: DateTime.utc(2027, 6, 1), tutup: DateTime.utc(2027, 6, 2)),
  _ujian('u-belum', 'Tryout Juni', terbit: true, buka: DateTime.utc(2027, 6, 1), tutup: DateTime.utc(2027, 6, 2)),
  _ujian('u-jalan', 'Tryout Mei Akbar', terbit: true, buka: DateTime.utc(2027, 5, 9), tutup: DateTime.utc(2027, 5, 11)),
  _ujian('u-tutup', 'Tryout April', terbit: true, buka: DateTime.utc(2027, 4, 1), tutup: DateTime.utc(2027, 4, 2)),
];

late GoRouter _router;

Future<void> _pasang(WidgetTester tester, List<Override> sumber, {double lebar = 1280, double tinggi = 800, double skala = 1.0, bool tunggu = true}) async {
  _router = GoRouter(
    initialLocation: '/admin/ujian',
    routes: [
      GoRoute(path: '/admin/ujian', builder: (context, state) => const HalamanDaftarUjian()),
      GoRoute(path: '/admin/ujian/:id', builder: (context, state) => Scaffold(body: Text('editor ${state.pathParameters['id']}'))),
    ],
  );
  addTearDown(_router.dispose);
  aturLayar(tester, lebar, tinggi);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      retry: (_, _) => null,
      overrides: [
        penggunaPalsu(null),
        detakProvider.overrideWith((ref) => Stream.value(_sekarang)),
        ...sumber,
      ],
      child: MaterialApp.router(routerConfig: _router, builder: skalaBuilder(skala)),
    ),
  );
  if (tunggu) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Override _daftar(List<Ujian> u) => semuaUjianProvider.overrideWith((ref) => Stream.value(u));

Finder _chip(String kunci) => find.byKey(ValueKey('saring-tryout-$kunci'));

String _label(WidgetTester tester, String kunci) => (tester.widget<ChoiceChip>(_chip(kunci)).label as Text).data!;

Future<void> _ketuk(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f.first);
  await tester.pumpAndSettle();
  await tester.tap(f.first);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  testWidgets('memuat: pesan Memuat tryout', (tester) async {
    await _pasang(tester, [semuaUjianProvider.overrideWith((ref) => const Stream<List<Ujian>>.empty())], tunggu: false);
    expect(find.text('Memuat tryout'), findsOneWidget);
  });

  testWidgets('kosong: Belum ada tryout tanpa kolom cari', (tester) async {
    await _pasang(tester, [_daftar(const [])]);
    expect(find.text('Belum ada tryout'), findsOneWidget);
    expect(find.byKey(const ValueKey('cari-tryout')), findsNothing);
  });

  testWidgets('tryout dari templat memakai estimasi UTBK dan jumlah benar segera; tryout kosong memakai bobot', (tester) async {
    for (final templat in [true, false]) {
      final repo = RepoTryoutPalsu(const []);
      addTearDown(repo.tutup);
      await _pasang(tester, [
        _daftar(const []),
        repoProvider.overrideWithValue(repo),
        authProvider.overrideWith((ref) => Stream.value(null)),
      ]);
      expect(find.textContaining('7 subtes, 160 soal, 195 menit'), findsOneWidget);
      await _ketuk(tester, find.widgetWithText(FilledButton, 'Buat tryout'));
      expect(find.text(templateUtbk.map((s) => s.nama).join(', ')), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Tryout Baru');
      await tester.pumpAndSettle();
      if (!templat) await _ketuk(tester, find.text('Kosong'));
      await _ketuk(tester, find.widgetWithText(FilledButton, 'Buat'));
      final (:judul, :subtes, :pengaturan) = repo.dibuat.single;
      expect(judul, 'Tryout Baru');
      expect(subtes, hasLength(templat ? 7 : 0));
      expect(pengaturan.metodeSkor, templat ? MetodeSkor.irt : MetodeSkor.bobot);
      expect(pengaturan.hasilSegera, templat);
      expect(pengaturan.acakOpsi, isTrue);
    }
  });

  test('templat UTBK: 160 soal, 195 menit, LIP 30 soal', () {
    expect(templateUtbk.fold(0, (n, s) => n + s.targetSoal), 160);
    expect(templateUtbk.fold(0, (n, s) => n + s.durasiDetik), 195 * 60);
    expect(templateUtbk.singleWhere((s) => s.id == 'lbi').targetSoal, 30);
  });

  testWidgets('galat: pesan ramah, Coba lagi memuat ulang', (tester) async {
    var gagal = true;
    await _pasang(tester, [
      semuaUjianProvider.overrideWith((ref) => gagal ? Stream<List<Ujian>>.error(Exception('permission-denied')) : Stream.value(_empat)),
    ]);
    expect(find.textContaining('Exception'), findsNothing);
    expect(find.text('Coba lagi'), findsOneWidget);
    gagal = false;
    await _ketuk(tester, find.text('Coba lagi'));
    expect(find.text('Tryout Juni'), findsOneWidget);
  });

  testWidgets('chip status berhitungan dengan aturan yang sama dengan label kartu', (tester) async {
    await _pasang(tester, [_daftar(_empat)]);
    expect(_label(tester, 'semua'), 'Semua (4)');
    expect(_label(tester, 'draf'), 'Draf (1)');
    expect(_label(tester, 'belumDibuka'), 'Belum dibuka (1)');
    expect(_label(tester, 'berlangsung'), 'Berlangsung (1)');
    expect(_label(tester, 'ditutup'), 'Ditutup (1)');
    // Label kartu tidak berubah.
    for (final l in ['Draf', 'Terbit · belum dibuka', 'Sedang berlangsung', 'Ditutup']) {
      expect(find.text(l), findsOneWidget, reason: l);
    }
    expect(find.text('Menampilkan 4 dari 4 tryout.'), findsOneWidget);

    await _ketuk(tester, _chip('berlangsung'));
    expect(find.text('Tryout Mei Akbar'), findsOneWidget);
    expect(find.text('Tryout Juni'), findsNothing);
    expect(find.text('Sedang berlangsung'), findsOneWidget);
    expect(find.text('Menampilkan 1 dari 4 tryout.'), findsOneWidget);

    await _ketuk(tester, _chip('ditutup'));
    expect(find.text('Tryout April'), findsOneWidget);
    expect(find.text('Tryout Mei Akbar'), findsNothing);
  });

  testWidgets('cari judul: hitungan chip ikut; tidak cocok lalu Tampilkan semua', (tester) async {
    await _pasang(tester, [_daftar(_empat)]);
    await tester.enterText(find.byKey(const ValueKey('cari-tryout')), 'akbar');
    await tester.pumpAndSettle();
    expect(_label(tester, 'semua'), 'Semua (2)');
    expect(_label(tester, 'draf'), 'Draf (1)');
    expect(_label(tester, 'ditutup'), 'Ditutup (0)');
    expect(find.text('Tryout Draf Akbar'), findsOneWidget);
    expect(find.text('Tryout Juni'), findsNothing);

    await _ketuk(tester, _chip('ditutup'));
    expect(find.text('Tidak ada yang cocok'), findsOneWidget);
    await _ketuk(tester, find.text('Tampilkan semua'));
    expect(find.text('Menampilkan 4 dari 4 tryout.'), findsOneWidget);
    expect(tester.widget<ChoiceChip>(_chip('semua')).selected, isTrue);
  });

  testWidgets('ketuk kartu membuka editor tryout', (tester) async {
    await _pasang(tester, [_daftar(_empat)]);
    await _ketuk(tester, find.text('Tryout Juni'));
    expect(find.text('editor u-belum'), findsOneWidget);
  });

  for (final (lebar, tinggi) in ukuranLayar) {
    for (final skala in skalaTeks) {
      testWidgets('tanpa overflow pada $lebar x $tinggi, skala teks $skala', (tester) async {
        await _pasang(tester, [_daftar(_empat)], lebar: lebar, tinggi: tinggi, skala: skala);
        expect(find.byKey(const ValueKey('cari-tryout')), findsOneWidget);
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  }
}
