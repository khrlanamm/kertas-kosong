import 'dart:ui' show Tristate;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/model.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/halaman/siswa/pembahasan.dart';
import 'package:portal/layanan/fungsi.dart';
import 'package:portal/widget/kotak_nomor.dart';

import '../bimbel/bantu/bantu_telusur.dart' show teksDibangun;
import '../bimbel/rute/bantu_rute.dart';

// Kotak nomor benar/salah di Pembahasan peserta (A-188).

SoalPembahasan _s(int i, {String subtes = 'pk', bool benar = false, bool dijawab = true}) => SoalPembahasan.dariMap({
  'id': '$subtes$i',
  'subtesId': subtes,
  'tipe': 'pg',
  'teks': 'Pertanyaan $subtes $i. ${'Kalimat panjang supaya kartunya tinggi. ' * 12}',
  'opsi': [
    {'id': 'a', 'teks': 'Satu'},
    {'id': 'b', 'teks': 'Dua'},
  ],
  'kunci': 'a',
  'jawaban': dijawab ? (benar ? 'a' : 'b') : null,
  'benar': benar,
  'pembahasan': 'Karena begitu.',
});

/// PK: ganjil benar, genap salah, nomor 12 tidak dijawab.
final _soal = [for (var i = 1; i <= 12; i++) _s(i, benar: i.isOdd, dijawab: i != 12)];

class _FungsiPalsu implements LayananFungsi {
  _FungsiPalsu(this.soal, this.stimulus);

  final List<SoalPembahasan> soal;
  final Map<String, StimulusPeserta> stimulus;

  @override
  Future<({List<SoalPembahasan> soal, Map<String, StimulusPeserta> stimulus})> pembahasan(String ujianId) async => (soal: soal, stimulus: stimulus);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pasang(
  WidgetTester tester, {
  double lebar = 390,
  double tinggi = 844,
  double skala = 1.0,
  DateTime? skorDihitung,
  Sesi? sesi,
  List<SoalPembahasan>? soal,
  Map<String, StimulusPeserta> stimulus = const {},
}) async {
  aturLayar(tester, lebar, tinggi);
  final ujian = Ujian(
    id: 'u1',
    judul: 'Tryout Contoh',
    terbit: true,
    buka: DateTime.utc(2027, 5, 1),
    tutup: DateTime.utc(2027, 5, 2),
    subtes: const [
      Subtes(id: 'pk', nama: 'Pengetahuan Kuantitatif', singkatan: 'PK', durasiDetik: 1200),
      Subtes(id: 'pu', nama: 'Penalaran Umum', singkatan: 'PU', durasiDetik: 1200),
    ],
    skorDihitung: skorDihitung,
    skorMetode: MetodeSkor.irt,
  );
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        fungsiProvider.overrideWithValue(_FungsiPalsu(soal ?? [..._soal, _s(1, subtes: 'pu', benar: true)], stimulus)),
        ujianProvider.overrideWith((ref, id) => Stream.value(ujian)),
        sesiProvider.overrideWith((ref, id) => AsyncData<Sesi?>(sesi)),
        detakProvider.overrideWith((ref) => Stream.value(DateTime.utc(2027, 5, 3))),
      ],
      child: MaterialApp(builder: skalaBuilder(skala), home: const HalamanPembahasan(ujianId: 'u1')),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _nomor(String id) => find.byKey(ValueKey('nomor-$id'));
Finder _isi(int i) => find.textContaining('Pertanyaan pk $i.', findRichText: true);

void main() {
  testWidgets('hasil subtes: jumlah selalu tampil, skor hanya sesudah terbit', (tester) async {
    const sesi = Sesi(id: 'u1_x', uid: 'x', ujianId: 'u1', selesai: true, hasil: {'pk': HasilSubtes(benar: 6, jumlah: 12, kosong: 1, skor: 512.3)});
    await _pasang(tester, sesi: sesi);
    expect(find.text('6 benar, 5 salah, 1 kosong'), findsOneWidget);
    await _pasang(tester, sesi: sesi, skorDihitung: DateTime.utc(2027, 5, 2, 4));
    expect(find.text('6 benar, 5 salah, 1 kosong · skor 512'), findsOneWidget);
  });

  testWidgets('isi soal yang mirip tanda format tampil apa adanya (A-226)', (tester) async {
    final soal = SoalPembahasan.dariMap({
      'id': 's1',
      'subtesId': 'pk',
      'tipe': 'pg',
      'teks': 'Hasil dari 2*3*4',
      'stimulusId': 'b1',
      'opsi': [
        {'id': 'a', 'teks': '> 5'},
        {'id': 'b', 'teks': '- 5'},
      ],
      'kunci': 'a',
      'jawaban': 'b',
      'benar': false,
      'pembahasan': '5.',
    });
    await _pasang(tester, soal: [soal], stimulus: const {'b1': StimulusPeserta('Bacaan', '+ 5')});
    await tester.tap(find.text('Bacaan'));
    await tester.pumpAndSettle();
    expect(teksDibangun(tester), containsAll(['Hasil dari 2*3*4', '> 5', '- 5', '5.', '+ 5']));
  });

  testWidgets('kotak nomor memuat hasil tiap soal di subtes terpilih', (tester) async {
    final semantik = tester.ensureSemantics();
    await _pasang(tester);
    expect(find.byType(KotakNomor), findsNWidgets(12));
    expect(find.bySemanticsLabel('Soal 1, benar'), findsOneWidget);
    expect(find.bySemanticsLabel('Soal 2, salah'), findsOneWidget);
    expect(find.bySemanticsLabel('Soal 12, tidak dijawab'), findsOneWidget);
    await tester.tap(find.text('PU'));
    await tester.pumpAndSettle();
    expect(find.byType(KotakNomor), findsOneWidget);
    semantik.dispose();
  });

  testWidgets('ketuk nomor menggulir ke pembahasannya; tombol naik kembali ke kotak nomor', (tester) async {
    await _pasang(tester);
    expect(find.byTooltip('Ke daftar nomor'), findsNothing);
    await tester.tap(_nomor('pk9'));
    await tester.pumpAndSettle();
    final y = tester.getTopLeft(_isi(9).first).dy;
    expect(y, inInclusiveRange(0, 400), reason: 'soal 9 di bagian atas layar');
    await tester.tap(find.byTooltip('Ke daftar nomor'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(_nomor('pk1')).dy, inInclusiveRange(0, 844));
    expect(find.byTooltip('Ke daftar nomor'), findsNothing);
  });

  group('gulir ke soal', () {
    double letak(WidgetTester tester) => tester.state<ScrollableState>(find.byType(Scrollable).first).position.pixels;

    testWidgets('pembaca layar menyala: satu ketukan langsung sampai, dan pembacaan lanjut dari judul soalnya', (tester) async {
      await _pasang(tester);
      // Ketukan pembaca layar datang tanpa peristiwa sentuh, jadi tidak ada riak tombol yang meminta frame.
      tester.semantics.tap(find.semantics.byLabel('Soal 3, benar'));
      expect(tester.binding.hasScheduledFrame, isTrue, reason: 'tanpa frame baru gulirannya tidak pernah mulai');
      await tester.pump();
      await tester.pump();
      final judul = find.text('Soal 3');
      expect(tester.getTopLeft(judul).dy, inInclusiveRange(kToolbarHeight, 200), reason: 'tanpa menunggu gerak');
      final fokus = FocusManager.instance.primaryFocus!.context!;
      expect(find.descendant(of: find.byElementPredicate((e) => e == fokus), matching: judul), findsOneWidget);
      expect(find.descendant(of: find.byElementPredicate((e) => e == fokus), matching: find.textContaining('Pertanyaan pk', findRichText: true)), findsNothing, reason: 'fokus di judulnya, bukan di halaman');
      expect(find.semantics.byPredicate((n) => n.label == 'Soal 3' && n.flagsCollection.isHeader && n.flagsCollection.isFocused == Tristate.isTrue), findsOne);

      // Tombol naik juga langsung.
      expect(letak(tester), greaterThan(600));
      tester.semantics.tap(find.semantics.byPredicate((n) => n.tooltip == 'Ke daftar nomor'));
      await tester.pump();
      expect(letak(tester), 0);

      // Nomor berikutnya: fokusnya ikut pindah ke judul yang baru.
      tester.semantics.tap(find.semantics.byLabel('Soal 9, benar'));
      await tester.pump();
      await tester.pump();
      expect(tester.getTopLeft(find.text('Soal 9')).dy, inInclusiveRange(kToolbarHeight, 200));
      expect(find.semantics.byPredicate((n) => n.label == 'Soal 9' && n.flagsCollection.isFocused == Tristate.isTrue), findsOne);
    });

    testWidgets('tanpa pembaca layar: isi bergeser halus ke soalnya dan kembali', semanticsEnabled: false, (tester) async {
      await _pasang(tester);
      await tester.tap(_nomor('pk9'));
      // Frame pertama memulai geseran, frame kedua mencatat waktu mulainya.
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final tengah = letak(tester);
      await tester.pumpAndSettle();
      final ujung = letak(tester);
      expect(tengah, inExclusiveRange(0, ujung), reason: 'masih bergeser pada 100 ms');
      expect(tester.getTopLeft(_isi(9).first).dy, inInclusiveRange(0, 400));

      await tester.tap(find.byTooltip('Ke daftar nomor'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(letak(tester), inExclusiveRange(0, ujung));
      await tester.pumpAndSettle();
      expect(letak(tester), 0);
    });

    testWidgets('gerakan dikurangi: langsung sampai, juga tanpa pembaca layar', semanticsEnabled: false, (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await _pasang(tester);
      await tester.tap(_nomor('pk9'));
      await tester.pump();
      await tester.pump();
      expect(tester.getTopLeft(_isi(9).first).dy, inInclusiveRange(0, 400));
    });
  });

  testWidgets('Hanya yang salah: nomor benar diredupkan; mengetuknya menampilkan semua soal lagi', (tester) async {
    await _pasang(tester);
    await tester.tap(find.text('Hanya yang salah'));
    await tester.pumpAndSettle();
    expect(tester.widget<KotakNomor>(_nomor('pk3')).redup, isTrue);
    expect(tester.widget<KotakNomor>(_nomor('pk4')).redup, isFalse);
    expect(_isi(3), findsNothing);
    await tester.tap(_nomor('pk3'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilterChip>(find.byType(FilterChip)).selected, isFalse);
    expect(tester.getTopLeft(_isi(3).first).dy, inInclusiveRange(0, 400));
  });

  for (final (l, t) in ukuranLayar) {
    for (final skala in skalaTeks) {
      testWidgets('${l.toInt()}x${t.toInt()} skala $skala tanpa overflow', (tester) async {
        await _pasang(tester, lebar: l, tinggi: t, skala: skala);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
