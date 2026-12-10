import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/model.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/halaman/admin/tab_soal.dart';

import '../../bimbel/rute/bantu_rute.dart';
import 'bantu_tryout.dart';

// Tab "Subtes & soal" tryout: di ponsel, subtes tampil sebagai strip chip (jumlah soal/target, ikon bila target belum
// terpenuhi) dan daftar lengkap dibuka lewat "Kelola subtes", supaya soal langsung terlihat. Layar lebar tetap dua kolom.

final _ujian = Ujian(
  id: 'u1',
  judul: 'Tryout Contoh',
  terbit: false,
  buka: DateTime.utc(2027, 5, 1),
  tutup: DateTime.utc(2027, 5, 2),
  subtes: const [
    Subtes(id: 'pu', nama: 'Penalaran Umum', singkatan: 'PU', durasiDetik: 1800, targetSoal: 1),
    Subtes(id: 'pk', nama: 'Pengetahuan Kuantitatif', singkatan: 'PK', durasiDetik: 1200, targetSoal: 20),
  ],
  jumlahSoal: const {'pu': 1, 'pk': 1},
);

Soal _soal(String id, String subtes, String teks) => Soal(
  id: id,
  subtesId: subtes,
  urutan: 1,
  tipe: TipeSoal.pg,
  teks: teks,
  opsi: const [Opsi('a', '3'), Opsi('b', '4')],
  kunciPg: 'b',
);

class _RepoGagal extends RepoTryoutPalsu {
  _RepoGagal(super.soal, {super.ujian});

  bool gagal = true;

  @override
  Stream<List<Soal>> pantauSoal(String ujianId) => gagal ? Stream.error(Exception('permission-denied')) : super.pantauSoal(ujianId);
}

Future<void> _pasang(WidgetTester tester, {RepoTryoutPalsu? repo, double lebar = 390, double tinggi = 844, double skala = 1.0}) async {
  aturLayar(tester, lebar, tinggi);
  final r = repo ?? RepoTryoutPalsu([_soal('s-pu', 'pu', 'Soal penalaran umum'), _soal('s-pk', 'pk', 'Soal kuantitatif')], ujian: _ujian);
  addTearDown(r.tutup);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      retry: (_, _) => null,
      overrides: [repoProvider.overrideWithValue(r)],
      child: MaterialApp(builder: skalaBuilder(skala), home: Scaffold(body: TabSoal(ujian: _ujian))),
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
