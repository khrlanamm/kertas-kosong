import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_bank.dart';
import 'package:portal/data/model.dart' show Soal, Subtes, TipeSoal, Ujian;
import 'package:portal/data/providers.dart' show semuaUjianProvider, soalProvider;
import 'package:portal/halaman/bimbel/banksoal/dialog_ambil.dart';
import 'package:portal/widget/kotak_nomor.dart';

import '../bantu/bantu_telusur.dart';
import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import '../rute/bantu_rute.dart';
import 'bantu_bank.dart';

// "Ambil dari bank soal" dari satu subtes tryout: hanya soal disetujui mapel itu yang ditawarkan, lalu disalin ke subtes tersebut.

SoalBank _s(String id, StatusBank status, int menit, {String mapel = 'pk', List<String> dipakai = const []}) => butirLengkap(
  id,
  status,
  teks: 'Isi soal $id',
  timpa: {
    'mapel': mapel,
    'dibuat': Timestamp.fromDate(DateTime.utc(2027, 1, 1, 0, menit)),
    'dipakaiDi': [
      for (final u in dipakai) {'ujianId': u, 'soalId': 'b-$id'},
    ],
  },
);

/// PK: 1 a disetujui, 2 b draf, 3 c dipakai tryout lain, 4 d sudah ada di tryout ini, 5 e disetujui. PM: 1 m disetujui.
final _soal = [
  _s('a', StatusBank.disetujui, 1),
  _s('b', StatusBank.draf, 2),
  _s('c', StatusBank.disetujui, 3, dipakai: ['lain']),
  _s('d', StatusBank.disetujui, 4, dipakai: ['u1']),
  _s('e', StatusBank.disetujui, 5),
  _s('m', StatusBank.disetujui, 1, mapel: 'pm'),
];

Ujian _u(String id) => Ujian(
  id: id,
  judul: id == 'u1' ? 'Tryout Contoh' : 'Tryout Lain',
  terbit: false,
  buka: DateTime.utc(2027, 5, 1),
  tutup: DateTime.utc(2027, 5, 2),
  subtes: const [Subtes(id: 'pk', nama: 'Pengetahuan Kuantitatif', singkatan: 'PK', durasiDetik: 1200, targetSoal: 4)],
  jumlahSoal: const {'pk': 1},
);

/// Repo terakhir yang dipasang [_buka].
late FakeRepoBimbel _repo;

/// [isi] adalah id soal yang benar-benar ada di tryout u1; null berarti gagal dimuat. [susunan] berganti seperti tab soal yang
/// melepas isinya saat lebar layar berubah.
Future<FakeFungsiBimbel> _buka(
  WidgetTester tester, {
  List<SoalBank>? soal,
  List<String>? isi,
  ValueNotifier<int>? susunan,
  double lebar = 390,
  double tinggi = 844,
  double skala = 1.0,
}) async {
  final repo = _repo = FakeRepoBimbel()
    ..isiProgramAdmin([programContoh()])
    ..isiBankSoalSemua(soal ?? _soal);
  addTearDown(repo.tutup);
  final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaBankSoal, {'disalin': 2, 'dilewati': []}, aksi: Kontrak.aksiKelolaBankSoalSalinKeTryout);
  final ujian = _u('u1');
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => Scaffold(
          body: Center(
            child: ValueListenableBuilder(
              valueListenable: susunan ?? ValueNotifier(0),
              builder: (_, n, _) => Builder(
                key: ValueKey(n),
                builder: (context) => TextButton(
                  onPressed: () => bukaAmbilBank(context, ujian: ujian, subtes: ujian.subtes.single),
                  child: const Text('buka'),
                ),
              ),
            ),
          ),
        ),
      ),
    ],
  );
  await pasangRouter(tester, router, [
    ...overrideBimbel(repo: repo, fungsi: fungsi, uid: uidAdminContoh, sekarang: waktuAktif),
    semuaUjianProvider.overrideWith((ref) => Stream.value([ujian, _u('lain')])),
    soalProvider.overrideWith(
      (ref, id) => isi == null
          ? Stream.error(StateError('tidak disiapkan'))
          : Stream.value([for (final x in isi) Soal(id: x, subtesId: 'pk', urutan: 1, tipe: TipeSoal.pg, teks: x)]),
    ),
  ], lebar: lebar, tinggi: tinggi, skala: skala);
  await tester.tap(find.text('buka'));
  await tester.pumpAndSettle();
  return fungsi;
}

Finder _kotak(String id) => find.byKey(ValueKey('ambil-$id'));

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  testWidgets('mapel subtes terpilih; hanya soal disetujui yang belum dipakai dan belum ada di tryout ini', (tester) async {
    await _buka(tester);
    expect(find.text('Pengetahuan Kuantitatif berisi 1 dari target 4 soal.'), findsOneWidget);
    expect(find.text('Pengetahuan Kuantitatif (4 disetujui)'), findsOneWidget);
    expect(find.byType(KotakNomor), findsNWidgets(2));
    expect(_kotak('a'), findsOneWidget);
    expect(_kotak('e'), findsOneWidget);
    expect(find.text('1 soal mapel ini sudah ada di tryout ini.'), findsOneWidget);
    await tester.tap(find.text('Belum dipakai'));
    await tester.pumpAndSettle();
    expect(_kotak('c'), findsOneWidget);
    expect(_kotak('d'), findsNothing, reason: 'sudah ada di tryout ini');
    expect(_kotak('b'), findsNothing, reason: 'draf');
  });

  testWidgets('ketuk nomor: tercentang dan isinya tampil; Lanjut membuka dialog salin ke subtes ini', (tester) async {
    final fungsi = await _buka(tester);
    expect(tester.widget<ButtonStyleButton>(tombolBank('Lanjut')).onPressed, isNull);
    await tester.tap(_kotak('a'));
    await tester.pumpAndSettle();
    expect(find.text('Isi soal a'), findsOneWidget);
    expect(find.textContaining('Nomor 1 ·'), findsOneWidget);
    await tester.tap(find.text('Pilih semua (2)'));
    await tester.pumpAndSettle();
    await tester.tap(tombolBank('Lanjut (2 soal)'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tryout-tujuan')), findsNothing, reason: 'tujuan sudah pasti');
    expect(find.text('Isi subtes: 1 menjadi 3 dari target 4 soal.'), findsOneWidget);
    await tester.tap(tombolBank('Salin ke tryout'));
    await tester.pumpAndSettle();
    final p = fungsi.panggilanUntuk(Kontrak.callableKelolaBankSoal, aksi: Kontrak.aksiKelolaBankSoalSalinKeTryout).single;
    expect((p.data['ujianId'], p.data['subtesId']), ('u1', 'pk'));
    expect(p.data['soalIds'], ['a', 'e']);
    expect(find.text('2 soal disalin ke Tryout Contoh.'), findsOneWidget);
  });

  testWidgets('isi tryout menentukan, bukan catatan pemakaian yang tertinggal', (tester) async {
    // d tercatat dipakai di u1 tetapi sudah dihapus dari sana; a ada di u1 walau tidak tercatat.
    await _buka(tester, isi: ['b-a', 'soal-lain']);
    expect(_kotak('d'), findsOneWidget);
    expect(_kotak('a'), findsNothing);
    expect(find.text('1 soal mapel ini sudah ada di tryout ini.'), findsOneWidget);
    await tester.tap(_kotak('d'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Sudah dipakai di'), findsNothing);
    await tester.tap(tombolBank('Lanjut (1 soal)'));
    await tester.pumpAndSettle();
    expect(find.text('Isi subtes: 1 menjadi 2 dari target 4 soal.'), findsOneWidget);
    expect(find.textContaining('akan dilewati'), findsNothing);
  });

  testWidgets('soal yang batal disetujui selagi jendela terbuka tidak ikut dikirim', (tester) async {
    await _buka(tester);
    await tester.tap(find.text('Pilih semua (2)'));
    await tester.pumpAndSettle();
    _repo.isiBankSoalSemua([_s('a', StatusBank.perluRevisi, 1), ..._soal.skip(1)]);
    await tester.pumpAndSettle();
    expect(tombolBank('Lanjut (1 soal)'), findsOneWidget);
  });

  testWidgets('pembuka dilepas selagi memilih (layar diputar): Lanjut tetap membuka dialog salin', (tester) async {
    final susunan = ValueNotifier(0);
    addTearDown(susunan.dispose);
    await _buka(tester, susunan: susunan);
    await tester.tap(_kotak('a'));
    await tester.pumpAndSettle();
    susunan.value = 1;
    await tester.pumpAndSettle();
    await tester.tap(tombolBank('Lanjut (1 soal)'));
    await tester.pumpAndSettle();
    expect(find.text('Subtes tujuan: Pengetahuan Kuantitatif (PK)'), findsOneWidget);
  });

  testWidgets('pilihan bertahan saat mapel diganti', (tester) async {
    await _buka(tester);
    await tester.tap(_kotak('a'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ambil-mapel')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Penalaran Matematika (1 disetujui)').last);
    await tester.pumpAndSettle();
    await tester.tap(_kotak('m'));
    await tester.pumpAndSettle();
    expect(tombolBank('Lanjut (2 soal)'), findsOneWidget);
    await tester.tap(find.text('Kosongkan'));
    await tester.pumpAndSettle();
    expect(tombolBank('Lanjut'), findsOneWidget);
  });

  testWidgets('semua sudah dipakai, dan bank tanpa soal disetujui: dijelaskan', (tester) async {
    await _buka(tester, soal: [_s('c', StatusBank.disetujui, 1, dipakai: ['lain'])]);
    expect(find.text('Semua soal mapel ini sudah pernah dipakai. Matikan filter untuk melihatnya.'), findsOneWidget);
    await _buka(tester, soal: [_s('b', StatusBank.draf, 1)]);
    expect(find.text('Belum ada soal yang disetujui di bank soal.'), findsOneWidget);
  });

  for (final (l, t) in ukuranLayar) {
    for (final skala in skalaTeks) {
      testWidgets('${l.toInt()}x${t.toInt()} skala $skala tanpa overflow', (tester) async {
        await _buka(tester, lebar: l, tinggi: t, skala: skala);
        await ketuk(tester, _kotak('a'));
        expect(tester.takeException(), isNull);
        final d = await telusuriSemua(tester, gulir: find.byType(Dialog));
        expect(d.teks, containsAll(['Ambil dari bank soal', 'Isi soal a', 'Batal']));
      });
    }
  }
}
