import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/model.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/halaman/admin/kartu_pembahasan.dart';
import 'package:portal/halaman/admin/tab_pengaturan.dart';
import 'package:portal/layanan/batas_tulis.dart';

import '../../bimbel/bantu/fixture_bimbel.dart' show jamTetap;
import '../../bimbel/rute/bantu_rute.dart';
import 'bantu_tryout.dart';

// Rilis kunci dan pembahasan: hanya lewat tombol admin di tab Hasil, hanya setelah tryout ditutup, dan ditarik lagi bila tryout
// yang sudah dirilis dibuka kembali lewat tab Pengaturan.

final _tutup = DateTime.utc(2027, 5, 2);

Ujian _ujian({required bool dirilis}) => Ujian(
  id: 'u1',
  judul: 'Tryout Contoh',
  terbit: true,
  buka: DateTime.utc(2027, 5, 1),
  tutup: _tutup,
  pengaturan: PengaturanUjian(tampilkanPembahasan: dirilis),
);

final _rilis = find.byKey(const ValueKey('rilis-pembahasan'));
final _tarik = find.byKey(const ValueKey('tarik-pembahasan'));

Future<RepoTryoutPalsu> _pasang(WidgetTester tester, Widget isi, {DateTime? sekarang}) async {
  final repo = RepoTryoutPalsu(const []);
  addTearDown(repo.tutup);
  aturLayar(tester, 390, 844);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      retry: (_, _) => null,
      overrides: [repoProvider.overrideWithValue(repo), jamTetap(sekarang ?? DateTime.utc(2027, 5, 3))],
      child: MaterialApp(home: Scaffold(body: isi)),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  test('tryout baru dan data tanpa kolom rilis: belum dirilis, sama dengan server', () {
    expect(const PengaturanUjian().tampilkanPembahasan, isFalse);
    expect(PengaturanUjian.dariMap(const <String, Object?>{}).tampilkanPembahasan, isFalse);
    expect(PengaturanUjian.dariMap(const {'tampilkanPembahasan': true}).tampilkanPembahasan, isTrue);
  });

  testWidgets('sebelum ditutup: tombol rilis mati dengan waktunya', (tester) async {
    await _pasang(tester, KartuPembahasan(ujian: _ujian(dirilis: false), tutup: false));
    expect(find.text('Belum dirilis'), findsOneWidget);
    expect(find.textContaining('Bisa dirilis setelah tryout ditutup'), findsOneWidget);
    expect(tester.widget<ButtonStyleButton>(_rilis).onPressed, isNull);
  });

  testWidgets('sesudah ditutup: rilis setelah konfirmasi, hanya satu kolom yang ditulis', (tester) async {
    final repo = await _pasang(tester, KartuPembahasan(ujian: _ujian(dirilis: false), tutup: true));
    await tester.tap(_rilis);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(repo.pembaruan, isEmpty);

    await tester.tap(_rilis);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Rilis'));
    await tester.pumpAndSettle();
    expect(repo.pembaruan, [
      {'pengaturan.tampilkanPembahasan': true},
    ]);
    expect(find.text('Pembahasan dirilis.'), findsOneWidget);
  });

  testWidgets('rilis selagi ada yang tercatat mengerjakan: diperingatkan, tetapi tetap bisa', (tester) async {
    final peringatan = find.textContaining('masih tercatat mengerjakan');
    await _pasang(tester, KartuPembahasan(ujian: _ujian(dirilis: false), tutup: true));
    await tester.tap(_rilis);
    await tester.pumpAndSettle();
    expect(peringatan, findsNothing);

    final repo = await _pasang(tester, KartuPembahasan(ujian: _ujian(dirilis: false), tutup: true, mengerjakan: 2));
    await tester.tap(_rilis);
    await tester.pumpAndSettle();
    expect(find.textContaining('2 peserta masih tercatat mengerjakan. Bila waktunya belum habis, kuncinya bisa sampai kepada mereka.'), findsOneWidget);
    expect(find.textContaining('Hitung skor dulu: portal menolak selama masih ada yang mengerjakan.'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Rilis'));
    await tester.pumpAndSettle();
    expect(repo.pembaruan, hasLength(1));
  });

  testWidgets('sudah dirilis: bisa ditarik; tryout lama yang akan terbuka otomatis diberi tahu', (tester) async {
    final repo = await _pasang(tester, KartuPembahasan(ujian: _ujian(dirilis: true), tutup: true));
    expect(find.text('Sudah dirilis'), findsOneWidget);
    await tester.tap(_tarik);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Tarik'));
    await tester.pumpAndSettle();
    expect(repo.pembaruan, [
      {'pengaturan.tampilkanPembahasan': false},
    ]);

    await _pasang(tester, KartuPembahasan(ujian: _ujian(dirilis: true), tutup: false));
    expect(find.text('Terbuka otomatis'), findsOneWidget);
    expect(tester.widget<ButtonStyleButton>(_tarik).onPressed, isNotNull);
  });

  testWidgets('gagal menyimpan: pesan ramah', (tester) async {
    final repo = await _pasang(tester, KartuPembahasan(ujian: _ujian(dirilis: false), tutup: true));
    repo.galatPerbarui = FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied');
    await tester.tap(_rilis);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Rilis'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Gagal menyimpan: Kamu tidak punya izin'), findsOneWidget);
    expect(tester.widget<ButtonStyleButton>(_rilis).onPressed, isNotNull);
  });

  testWidgets('koneksi terputus: perubahannya tidak disebut gagal, karena terkirim sendiri sesudah tersambung', (tester) async {
    final repo = await _pasang(tester, KartuPembahasan(ujian: _ujian(dirilis: true), tutup: true));
    repo.galatPerbarui = GalatTertunda(Future.value());
    await tester.tap(_tarik);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Tarik'));
    await tester.pumpAndSettle();
    expect(find.text(galatTulisTertunda.pesan), findsOneWidget);
    expect(find.textContaining('Gagal'), findsNothing);
  });

  group('simpan Pengaturan', () {
    Future<Map<String, Object?>> simpan(WidgetTester tester, {required bool dirilis, required DateTime sekarang}) async {
      final repo = await _pasang(tester, TabPengaturan(ujian: _ujian(dirilis: dirilis)), sekarang: sekarang);
      expect(find.textContaining('merilisnya di tab Hasil', skipOffstage: false), findsWidgets);
      await tester.enterText(find.widgetWithText(TextField, 'Judul'), 'Judul baru');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('simpan-pengaturan')));
      await tester.pumpAndSettle();
      return repo.pembaruan.single;
    }

    testWidgets('sudah ditutup: keadaan rilis tidak ikut ditulis', (tester) async {
      expect(await simpan(tester, dirilis: true, sekarang: DateTime.utc(2027, 5, 3)), {'judul': 'Judul baru'});
      expect(await simpan(tester, dirilis: false, sekarang: DateTime.utc(2027, 5, 3)), {'judul': 'Judul baru'});
    });

    testWidgets('belum ditutup: rilis ditarik dengan pesan', (tester) async {
      expect(await simpan(tester, dirilis: true, sekarang: DateTime.utc(2027, 4, 1)), {'judul': 'Judul baru', 'pengaturan.tampilkanPembahasan': false});
      expect(find.text('Pengaturan tersimpan. Pembahasan ditarik karena tryout belum ditutup.'), findsOneWidget);
    });
  });
}
