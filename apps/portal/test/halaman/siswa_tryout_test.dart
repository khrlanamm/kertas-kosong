import 'dart:async';

import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/providers_bimbel.dart' show konteksSayaProvider, KonteksSaya;
import 'package:portal/data/model.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/halaman/siswa/daftar_tryout.dart';
import 'package:portal/halaman/siswa/detail_ujian.dart';
import 'package:portal/halaman/siswa/pengerjaan.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/layanan/fungsi.dart';
import 'package:portal/layanan/repo.dart';

// Halaman tryout siswa: galat ramah dengan Coba lagi, subtes tanpa soal yang punya jalan kembali, Kumpulkan dari daftar soal,
// dan penanda gagal simpan yang ringkas di ponsel.

const _galatFirestore = 'unavailable';

class _Fungsi implements LayananFungsi {
  _Fungsi(this.data);

  DataPengerjaan data;
  final List<String> dikumpulkan = [];

  @override
  Future<DataPengerjaan> mulaiSubtes(String ujianId, String subtesId) async => data;

  @override
  Future<({bool semuaSelesai, int? benar, int? jumlah})> kumpulkanSubtes(String ujianId, String subtesId) async {
    dikumpulkan.add(subtesId);
    return (semuaSelesai: false, benar: null, jumlah: null);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Repo implements Repo {
  bool gagalSimpan = false;
  final List<String> disimpan = [];

  @override
  Stream<DateTime?> pantauBatas(String ujianId, String uid, String subtesId) => StreamController<DateTime?>().stream;

  @override
  Future<void> simpanJawaban(String ujianId, String uid, String subtesId, String soalId, Object? jawaban) async {
    if (gagalSimpan) throw FirebaseException(plugin: 'cloud_firestore', code: _galatFirestore);
    disimpan.add(soalId);
  }

  @override
  Future<void> simpanRagu(String ujianId, String uid, String subtesId, String soalId, bool ragu) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

DataPengerjaan _data({int jumlahSoal = 3}) => DataPengerjaan(
  status: 'baru',
  sekarang: DateTime.now(),
  batas: DateTime.now().add(const Duration(hours: 1)),
  namaSubtes: 'Penalaran Umum',
  soal: [
    for (var i = 1; i <= jumlahSoal; i++)
      SoalPeserta(id: 's$i', tipe: TipeSoal.pg, teks: 'Soal nomor $i', opsi: [for (final k in ['A', 'B']) Opsi(k, 'Pilihan $k')]),
  ],
  stimulus: const {},
  jawaban: const {},
  ragu: const {},
  pengawasan: false,
);

final _ujian = Ujian(
  id: 'u1',
  judul: 'Tryout Contoh',
  terbit: true,
  buka: DateTime.utc(2027, 1, 1),
  tutup: DateTime.utc(2027, 12, 31),
  subtes: const [Subtes(id: 'pu', nama: 'Penalaran Umum', singkatan: 'PU', durasiDetik: 1200)],
);

Future<GoRouter> _pasang(
  WidgetTester tester, {
  required String lokasi,
  _Fungsi? fungsi,
  _Repo? repo,
  Stream<List<Ujian>>? daftar,
  Stream<Ujian?>? ujian,
  double lebar = 390,
}) async {
  tester.view.physicalSize = Size(lebar, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: lokasi,
    routes: [
      GoRoute(path: '/ujian', builder: (context, state) => const Scaffold(body: HalamanDaftarTryout())),
      GoRoute(path: '/ujian/:id', builder: (context, state) => HalamanDetailUjian(ujianId: state.pathParameters['id']!)),
      GoRoute(
        path: '/ujian/:id/kerjakan/:subtes',
        builder: (context, state) => HalamanPengerjaan(ujianId: state.pathParameters['id']!, subtesId: state.pathParameters['subtes']!),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        authProvider.overrideWith((ref) => Stream.value(null)),
        penggunaProvider.overrideWith((ref) => Stream<Pengguna?>.value(null)),
        sesiSayaProvider.overrideWith((ref) => Stream.value(const <Sesi>[])),
        konteksSayaProvider.overrideWithValue(const AsyncData<KonteksSaya?>(null)),
        detakProvider.overrideWith((ref) => Stream.value(DateTime.utc(2027, 6, 1))),
        ujianTerbitProvider.overrideWith((ref) => daftar ?? Stream.value(const <Ujian>[])),
        ujianProvider.overrideWith((ref, id) => ujian ?? Stream.value(_ujian)),
        fungsiProvider.overrideWithValue(fungsi ?? _Fungsi(_data())),
        repoProvider.overrideWithValue(repo ?? _Repo()),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

Stream<T> _gagal<T>() => Stream<T>.error(FirebaseException(plugin: 'cloud_firestore', code: _galatFirestore));

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('galat ramah', () {
    testWidgets('daftar tryout: pesan Indonesia tanpa galat mentah, dan Coba lagi', (tester) async {
      await _pasang(tester, lokasi: '/ujian', daftar: _gagal());
      expect(find.text(GalatBimbel.pesanPerKode[_galatFirestore] ?? GalatBimbel.pesanUmum), findsOneWidget);
      expect(find.textContaining('FirebaseException'), findsNothing);
      expect(find.textContaining('cloud_firestore'), findsNothing);
      expect(find.text('Coba lagi'), findsOneWidget);
    });

    testWidgets('detail tryout: pesan Indonesia tanpa galat mentah, dan Coba lagi', (tester) async {
      await _pasang(tester, lokasi: '/ujian/u1', ujian: _gagal());
      expect(find.text(GalatBimbel.pesanPerKode[_galatFirestore] ?? GalatBimbel.pesanUmum), findsOneWidget);
      expect(find.textContaining('cloud_firestore'), findsNothing);
      expect(find.text('Coba lagi'), findsOneWidget);
    });
  });

  group('pengerjaan', () {
    testWidgets('subtes tanpa soal: bilah atas dengan tombol kembali ke detail tryout', (tester) async {
      final router = await _pasang(tester, lokasi: '/ujian/u1/kerjakan/pu', fungsi: _Fungsi(_data(jumlahSoal: 0)));
      expect(find.text('Subtes ini belum memiliki soal.'), findsOneWidget);
      expect(find.byType(AppBar), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/ujian/u1');
    });

    testWidgets('ponsel: Kumpulkan dari daftar soal menutup laci dan meminta konfirmasi yang sama', (tester) async {
      final fungsi = _Fungsi(_data());
      final router = await _pasang(tester, lokasi: '/ujian/u1/kerjakan/pu', fungsi: fungsi);
      // Soal pertama: tombol Kumpulkan di bilah bawah belum ada.
      expect(find.text('Kumpulkan'), findsNothing);
      await tester.tap(find.byTooltip('Daftar soal'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('kumpulkan-dari-daftar')));
      await tester.pumpAndSettle();
      expect(find.byType(Drawer), findsNothing);
      expect(find.text('Kumpulkan Penalaran Umum?'), findsOneWidget);
      expect(find.textContaining('Belum dijawab: 3 soal.'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Kumpulkan'));
      await tester.pumpAndSettle();
      expect(fungsi.dikumpulkan, ['pu']);
      expect(router.state.uri.path, '/ujian/u1');
    });

    testWidgets('ponsel: memilih nomor di daftar soal menutup laci tanpa pesan tombol Kumpulkan', (tester) async {
      await _pasang(tester, lokasi: '/ujian/u1/kerjakan/pu');
      await tester.tap(find.byTooltip('Daftar soal'));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(Drawer), matching: find.text('3')));
      await tester.pumpAndSettle();
      expect(find.byType(Drawer), findsNothing);
      expect(find.text('Soal nomor 3'), findsOneWidget);
      expect(find.text('Gunakan tombol Kumpulkan untuk menyelesaikan subtes.'), findsNothing);
    });

    testWidgets('layar lebar: Kumpulkan di panel daftar soal, Batal tidak mengumpulkan', (tester) async {
      final fungsi = _Fungsi(_data());
      await _pasang(tester, lokasi: '/ujian/u1/kerjakan/pu', fungsi: fungsi, lebar: 1280);
      await tester.tap(find.byKey(const ValueKey('kumpulkan-dari-daftar')));
      await tester.pumpAndSettle();
      expect(find.text('Kumpulkan Penalaran Umum?'), findsOneWidget);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(fungsi.dikumpulkan, isEmpty);
    });

    testWidgets('ponsel: gagal simpan berupa ikon bertooltip, bukan tombol teks panjang; ketuk mencoba lagi', (tester) async {
      final repo = _Repo()..gagalSimpan = true;
      await _pasang(tester, lokasi: '/ujian/u1/kerjakan/pu', repo: repo);
      await tester.tap(find.text('Pilihan A'));
      await tester.pumpAndSettle();
      final penanda = find.byKey(const ValueKey('gagal-simpan'));
      expect(penanda, findsOneWidget);
      expect(tester.widget(penanda), isA<IconButton>());
      expect(find.byTooltip('Gagal menyimpan. Coba lagi'), findsOneWidget);
      expect(find.text('Gagal menyimpan. Coba lagi'), findsNothing);
      expect(tester.takeException(), isNull);
      repo.gagalSimpan = false;
      await tester.tap(penanda);
      await tester.pumpAndSettle();
      expect(repo.disimpan, ['s1']);
      expect(penanda, findsNothing);
    });

    testWidgets('layar lebar: gagal simpan tetap tombol berlabel', (tester) async {
      final repo = _Repo()..gagalSimpan = true;
      await _pasang(tester, lokasi: '/ujian/u1/kerjakan/pu', repo: repo, lebar: 1280);
      await tester.tap(find.text('Pilihan A'));
      await tester.pumpAndSettle();
      expect(find.text('Gagal menyimpan. Coba lagi'), findsOneWidget);
    });
  });
}
