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
import 'package:portal/util/tutup_popup.dart';
import 'package:portal/widget/jawaban.dart';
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

/// [subtes] menggantikan subtes bawaannya, tanpa isi.
Ujian _u(String id, {Subtes? subtes}) => Ujian(
  id: id,
  judul: id == 'u1' ? 'Tryout Contoh' : 'Tryout Lain',
  terbit: false,
  buka: DateTime.utc(2027, 5, 1),
  tutup: DateTime.utc(2027, 5, 2),
  subtes: [subtes ?? const Subtes(id: 'pk', nama: 'Pengetahuan Kuantitatif', singkatan: 'PK', durasiDetik: 1200, targetSoal: 4)],
  jumlahSoal: subtes == null ? const {'pk': 1} : const {},
);

/// Repo dan router terakhir yang dipasang [_buka].
late FakeRepoBimbel _repo;
late GoRouter _router;

/// [isi] adalah id soal yang benar-benar ada di tryout u1; null berarti gagal dimuat. [susunan] berganti seperti tab soal yang
/// melepas isinya saat lebar layar berubah. [subtes] menggantikan subtes tujuan (Pengetahuan Kuantitatif).
Future<FakeFungsiBimbel> _buka(
  WidgetTester tester, {
  List<SoalBank>? soal,
  List<String>? isi,
  ValueNotifier<int>? susunan,
  Subtes? subtes,
  double lebar = 390,
  double tinggi = 844,
  double skala = 1.0,
}) async {
  final repo = _repo = FakeRepoBimbel()
    ..isiProgramAdmin([programContoh()])
    ..isiBankSoalSemua(soal ?? _soal);
  addTearDown(repo.tutup);
  final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaBankSoal, {'disalin': 2, 'dilewati': []}, aksi: Kontrak.aksiKelolaBankSoalSalinKeTryout);
  final ujian = _u('u1', subtes: subtes);
  final router = _router = GoRouter(
    routes: [
      GoRoute(path: '/lain', builder: (context, state) => const Scaffold(body: Text('halaman lain'))),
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
  addTearDown(tutupPopupSaatPindah(router));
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

Future<void> _pilihMapel(WidgetTester tester, String tulisan) async {
  await tester.tap(find.byKey(const ValueKey('ambil-mapel')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(tulisan).last);
  await tester.pumpAndSettle();
}

Future<void> _tekan(WidgetTester tester, Finder f) async {
  await tester.tap(f);
  await tester.pumpAndSettle();
}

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

  group('pilihan tidak hilang (A-228)', () {
    testWidgets('ketukan di luar jendela tidak menutupnya', (tester) async {
      await _buka(tester);
      await _tekan(tester, _kotak('a'));
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(tombolBank('Lanjut (1 soal)'), findsOneWidget);
    });

    testWidgets('Kembali dari jendela salin: pilihan, mapel, dan filternya tetap, dan bisa dilanjutkan lagi', (tester) async {
      final fungsi = await _buka(tester);
      await _tekan(tester, find.text('Belum dipakai'));
      await _tekan(tester, _kotak('c'));
      await _pilihMapel(tester, 'Penalaran Matematika (1 disetujui)');
      await _tekan(tester, _kotak('m'));
      for (var i = 0; i < 2; i++) {
        await _tekan(tester, tombolBank('Lanjut (2 soal)'));
        expect(find.text('Salin ke tryout'), findsWidgets);
        expect(tombolBank('Batal'), findsNothing);
        await _tekan(tester, tombolBank('Kembali'));
        expect(find.text('Ambil dari bank soal'), findsOneWidget);
        expect(find.text('Penalaran Matematika (1 disetujui)'), findsOneWidget);
        expect(tester.widget<FilterChip>(find.widgetWithText(FilterChip, 'Belum dipakai')).selected, isFalse);
      }
      await _tekan(tester, tombolBank('Lanjut (2 soal)'));
      await _tekan(tester, tombolBank('Salin ke tryout'));
      final p = fungsi.panggilanUntuk(Kontrak.callableKelolaBankSoal, aksi: Kontrak.aksiKelolaBankSoalSalinKeTryout);
      expect([for (final x in p) ...x.data['soalIds'] as List], ['c', 'm']);
      await _tekan(tester, tombolBank('Selesai'));
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('alamat berganti saat jendela salin terbuka: tidak ada jendela yang muncul lagi', (tester) async {
      await _buka(tester);
      await _tekan(tester, _kotak('a'));
      await _tekan(tester, tombolBank('Lanjut (1 soal)'));
      _router.go('/lain');
      await tester.pumpAndSettle();
      expect(find.text('halaman lain'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('jumlah sesudah disalin tampil sebelum Lanjut, dan menyebut target yang terlewati', (tester) async {
      await _buka(tester, soal: [..._soal, _s('f', StatusBank.disetujui, 6), _s('g', StatusBank.disetujui, 7)]);
      expect(find.textContaining('Dengan pilihan ini'), findsNothing);
      await _tekan(tester, _kotak('a'));
      expect(find.text('Dengan pilihan ini Pengetahuan Kuantitatif menjadi 2 dari target 4 soal.').hitTestable(), findsOneWidget);
      await _tekan(tester, find.text('Pilih semua (4)'));
      expect(find.text('Dengan pilihan ini Pengetahuan Kuantitatif menjadi 5 dari target 4 soal, melebihi target.').hitTestable(), findsOneWidget);

      await _buka(tester, subtes: const Subtes(id: 'pk', nama: 'Pengetahuan Kuantitatif', durasiDetik: 1200));
      await _tekan(tester, _kotak('a'));
      expect(find.text('Dengan pilihan ini Pengetahuan Kuantitatif menjadi 1 soal.'), findsOneWidget);
    });
  });

  group('cuplikan (A-228)', () {
    final banyak = [for (var i = 1; i <= 57; i++) _s('q$i', StatusBank.disetujui, i)];

    testWidgets('ponsel, 57 nomor: cuplikan nomor yang diketuk langsung terlihat tanpa menggulir', (tester) async {
      await _buka(tester, soal: banyak);
      final letak = tester.getTopLeft(_kotak('q1'));
      await _tekan(tester, _kotak('q1'));
      expect(find.text('Isi soal q1').hitTestable(), findsOneWidget);
      expect(find.text('Lihat soal lengkap').hitTestable(), findsOneWidget);
      expect(tester.getTopLeft(_kotak('q1')), letak, reason: 'kisi nomor tetap di tempatnya');
      await ketuk(tester, _kotak('q2'));
      expect(find.text('Isi soal q2').hitTestable(), findsOneWidget);
    });

    testWidgets('Lihat soal lengkap: bacaan, pilihan, kunci, pembahasan, dan pilihannya bisa dibatalkan', (tester) async {
      final a = butirLengkap('a', StatusBank.disetujui, teks: 'Isi soal a', timpa: {
        'stimulus': {'judul': 'Teks hutan', 'teks': 'Hutan kota menyerap polusi.'},
      });
      final bs = butirBank('benar-salah', id: 'bs', timpa: {'status': 'disetujui', 'mapel': 'pk'});
      await _buka(tester, soal: [a, bs]);
      await _tekan(tester, _kotak('a'));
      expect(find.text('Hutan kota menyerap polusi.'), findsNothing);
      await _tekan(tester, find.text('Lihat soal lengkap'));
      for (final t in ['Teks hutan', 'Hutan kota menyerap polusi.', 'Pembahasan', 'Dua ditambah dua sama dengan empat.']) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      expect(find.byType(InputJawaban), findsOneWidget);
      expect(tester.widget<InputJawaban>(find.byType(InputJawaban)).kunci, a.soal.kunci);
      await _tekan(tester, tombolBank('Tutup'));
      expect(tombolBank('Lanjut (1 soal)'), findsOneWidget);
      await _tekan(tester, find.text('Lihat soal lengkap'));
      await _tekan(tester, tombolBank('Batalkan pilihan'));
      expect(tombolBank('Lanjut'), findsOneWidget);
      await _tekan(tester, find.text('Lihat soal lengkap'));
      await _tekan(tester, tombolBank('Pilih soal ini'));
      expect(tombolBank('Lanjut (1 soal)'), findsOneWidget);
      // Tabel benar/salah mengukur lebarnya sendiri.
      await _tekan(tester, _kotak('bs'));
      await _tekan(tester, find.text('Lihat soal lengkap'));
      expect(tester.takeException(), isNull);
      expect(find.byType(InputJawaban), findsOneWidget);
    });
  });

  group('mapel subtes (A-228)', () {
    const belum =
        'Belum ada soal Literasi dalam Bahasa Indonesia yang disetujui di bank soal. '
        'Pilih mapel lain hanya bila soalnya memang untuk subtes ini.';
    const beda = 'Soal Pengetahuan Kuantitatif akan masuk ke subtes Literasi dalam Bahasa Indonesia. Pastikan memang itu yang kamu mau.';
    const lbi = Subtes(id: 'lbi', nama: 'Literasi dalam Bahasa Indonesia', singkatan: 'LBI', durasiDetik: 1200);

    testWidgets('mapelnya belum punya soal disetujui: tidak membuka mapel lain sendiri, dan yang dipilih diperingatkan', (tester) async {
      await _buka(tester, subtes: lbi);
      expect(find.text(belum), findsOneWidget);
      expect(find.byType(KotakNomor), findsNothing);
      expect(find.textContaining('Pilih semua'), findsNothing);
      expect(tester.widget<ButtonStyleButton>(tombolBank('Lanjut')).onPressed, isNull);
      await _pilihMapel(tester, 'Pengetahuan Kuantitatif (4 disetujui)');
      expect(find.text(belum), findsNothing);
      await _tekan(tester, _kotak('a'));
      await _tekan(tester, tombolBank('Lanjut (1 soal)'));
      expect(find.text(beda), findsOneWidget);
    });

    testWidgets('mapel yang sama: tanpa peringatan', (tester) async {
      await _buka(tester);
      await _tekan(tester, _kotak('a'));
      await _tekan(tester, tombolBank('Lanjut (1 soal)'));
      expect(find.textContaining('akan masuk ke subtes'), findsNothing);
    });

    testWidgets('subtes buatan sendiri: mapelnya dipilih admin, tanpa peringatan', (tester) async {
      await _buka(tester, subtes: const Subtes(id: 'x1', nama: 'Campuran', durasiDetik: 1200));
      expect(find.text('Nama subtes ini tidak sama dengan mapel mana pun di bank soal. Pilih mapelnya.'), findsOneWidget);
      expect(find.byType(KotakNomor), findsNothing);
      await _pilihMapel(tester, 'Pengetahuan Kuantitatif (4 disetujui)');
      await _tekan(tester, _kotak('a'));
      await _tekan(tester, tombolBank('Lanjut (1 soal)'));
      expect(find.textContaining('akan masuk ke subtes'), findsNothing);
    });

    testWidgets('mapel yang dibuka kehilangan soal disetujui terakhirnya: kembali ke mapel subtes, tanpa galat', (tester) async {
      await _buka(tester);
      await _pilihMapel(tester, 'Penalaran Matematika (1 disetujui)');
      _repo.isiBankSoalSemua([..._soal.take(5), _s('m', StatusBank.perluRevisi, 1, mapel: 'pm')]);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Pengetahuan Kuantitatif (4 disetujui)'), findsOneWidget);
    });
  });

  for (final (l, t) in ukuranLayar) {
    for (final skala in skalaTeks) {
      testWidgets('${l.toInt()}x${t.toInt()} skala $skala tanpa overflow', (tester) async {
        await _buka(tester, lebar: l, tinggi: t, skala: skala);
        await ketuk(tester, _kotak('a'));
        expect(tester.takeException(), isNull);
        final d = await telusuriSemua(tester, gulir: find.byType(Dialog));
        expect(d.teks, containsAll(['Ambil dari bank soal', 'Isi soal a', 'Lihat soal lengkap', 'Batal']));
        await ketuk(tester, find.text('Lihat soal lengkap'));
        final lengkap = await telusuriSemua(tester, gulir: find.byType(Dialog).last);
        expect(lengkap.teks, containsAll(['Pembahasan', 'Tutup', 'Batalkan pilihan']));
      });
    }
  }
}
