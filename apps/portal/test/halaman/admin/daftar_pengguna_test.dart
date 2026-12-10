import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/model.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/halaman/admin/daftar_pengguna.dart';
import 'package:portal/layanan/repo.dart';

import '../../bimbel/rute/bantu_rute.dart';

// Daftar pengguna admin: cari, chip peran berhitungan, ringkasan "Menampilkan X dari Y pengguna." yang mengikuti saringan,
// kosong-saring, baris dua lapis (kontak, profil), galat ramah, dan ubah peran.

class _RepoPeran implements Repo {
  final List<(String, Peran)> peran = [];
  Object? galat;

  @override
  Future<void> aturPeran(String uid, Peran p) async {
    if (galat != null) throw galat!;
    peran.add((uid, p));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _tiga = [
  const Pengguna(
    uid: 'a1',
    nama: 'Ani Admin',
    email: 'ani@contoh.id',
    peran: Peran.admin,
    noHp: '0811',
    instagram: 'ani.admin',
  ),
  const Pengguna(
    uid: 's1',
    nama: 'Budi Siswa',
    email: 'budi@contoh.id',
    peran: Peran.siswa,
    noHp: '0812',
    jenjang: 'sma',
    sekolah: 'SMA Contoh 1',
    kelas: 'XII',
    kota: 'Kota Malang',
    negara: 'Indonesia',
  ),
  const Pengguna(uid: 's2', nama: 'Citra Siswa', email: 'citra@contoh.id', peran: Peran.siswa, kota: 'Surabaya'),
];

Future<_RepoPeran> _pasang(WidgetTester tester, {List<Override> sumber = const [], double lebar = 1280, double tinggi = 800, double skala = 1.0}) async {
  final repo = _RepoPeran();
  aturLayar(tester, lebar, tinggi);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      retry: (_, _) => null,
      overrides: [
        repoProvider.overrideWithValue(repo),
        penggunaPalsu(null),
        authProvider.overrideWith((ref) => Stream.value(null)),
        if (sumber.isEmpty) semuaPenggunaProvider.overrideWith((ref) => Stream.value(_tiga)),
        ...sumber,
      ],
      child: MaterialApp(builder: skalaBuilder(skala), home: const HalamanDaftarPengguna()),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

Finder _chip(String kunci) => find.byKey(ValueKey('saring-pengguna-$kunci'));

String _label(WidgetTester tester, String kunci) => (tester.widget<ChoiceChip>(_chip(kunci)).label as Text).data!;

Future<void> _cari(WidgetTester tester, String teks) async {
  await tester.enterText(find.byKey(const ValueKey('cari-pengguna')), teks);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  testWidgets('chip peran berhitungan dan ringkasan mengikuti saringan', (tester) async {
    await _pasang(tester);
    expect(find.text('Cari nama, email, Instagram, status, sekolah, kampus, atau kota'), findsOneWidget);
    expect(_label(tester, 'semua'), 'Semua (3)');
    expect(_label(tester, 'siswa'), 'Siswa (2)');
    expect(_label(tester, 'admin'), 'Admin (1)');
    expect(find.text('Menampilkan 3 dari 3 pengguna.'), findsOneWidget);

    await tester.tap(_chip('admin'));
    await tester.pumpAndSettle();
    expect(find.text('Ani Admin'), findsOneWidget);
    expect(find.text('Budi Siswa'), findsNothing);
    expect(find.text('Menampilkan 1 dari 3 pengguna.'), findsOneWidget);
  });

  testWidgets('cari: hitungan chip dan ringkasan ikut; tidak cocok lalu Tampilkan semua', (tester) async {
    await _pasang(tester);
    await _cari(tester, 'malang');
    expect(find.text('Budi Siswa'), findsOneWidget);
    expect(find.text('Citra Siswa'), findsNothing);
    expect(_label(tester, 'semua'), 'Semua (1)');
    expect(_label(tester, 'admin'), 'Admin (0)');
    expect(find.text('Menampilkan 1 dari 3 pengguna.'), findsOneWidget);

    await tester.tap(_chip('admin'));
    await tester.pumpAndSettle();
    expect(find.text('Tidak ada yang cocok'), findsOneWidget);
    await tester.tap(find.text('Tampilkan semua'));
    await tester.pumpAndSettle();
    expect(find.text('Menampilkan 3 dari 3 pengguna.'), findsOneWidget);
    expect(tester.widget<ChoiceChip>(_chip('semua')).selected, isTrue);
  });

  testWidgets('subjudul dua baris: kontak lalu profil', (tester) async {
    await _pasang(tester);
    expect(find.text('budi@contoh.id · 0812'), findsOneWidget);
    expect(find.text('Siswa SMA · SMA Contoh 1 · Kelas XII · Kota Malang, Indonesia'), findsOneWidget);
    expect(find.text('ani@contoh.id · 0811 · @ani.admin'), findsOneWidget);
    expect(find.text('citra@contoh.id'), findsOneWidget);
    expect(find.text('Surabaya'), findsOneWidget);
  });

  testWidgets('ubah peran: konfirmasi, simpan; galat tampil ramah', (tester) async {
    final repo = await _pasang(tester);
    await tester.tap(find.byType(DropdownButton<Peran>).at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Admin').last);
    await tester.pumpAndSettle();
    expect(find.text('Jadikan admin?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Ubah peran'));
    await tester.pumpAndSettle();
    expect(repo.peran.single, ('s1', Peran.admin));
    expect(find.text('Peran Budi Siswa diubah.'), findsOneWidget);

    repo.galat = Exception('permission-denied');
    await tester.tap(find.byType(DropdownButton<Peran>).at(2));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Admin').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Ubah peran'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Gagal mengubah peran: '), findsOneWidget);
    expect(find.textContaining('Exception'), findsNothing);
  });

  testWidgets('galat memuat: pesan ramah dan Coba lagi', (tester) async {
    var gagal = true;
    await _pasang(tester, sumber: [
      semuaPenggunaProvider.overrideWith((ref) => gagal ? Stream<List<Pengguna>>.error(Exception('unavailable')) : Stream.value(_tiga)),
    ]);
    expect(find.textContaining('Exception'), findsNothing);
    gagal = false;
    await tester.tap(find.text('Coba lagi'));
    await tester.pumpAndSettle();
    expect(find.text('Ani Admin'), findsOneWidget);
  });

  testWidgets('kosong: Belum ada pengguna', (tester) async {
    await _pasang(tester, sumber: [semuaPenggunaProvider.overrideWith((ref) => Stream.value(const <Pengguna>[]))]);
    expect(find.text('Belum ada pengguna'), findsOneWidget);
  });

  for (final (lebar, tinggi) in ukuranLayar) {
    for (final skala in skalaTeks) {
      testWidgets('tanpa overflow pada $lebar x $tinggi, skala teks $skala', (tester) async {
        await _pasang(tester, lebar: lebar, tinggi: tinggi, skala: skala);
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  }
}
