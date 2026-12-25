import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/model.dart';
import 'package:portal/tema.dart';
import 'package:portal/widget/jawaban.dart';
import 'package:portal/widget/konten.dart';

import '../bimbel/bantu/bantu_telusur.dart' show paragraf, teksDibangun;
import '../bimbel/bantu/fixture_bimbel.dart' show muatFontPortal;
import 'bantu_konten.dart';

const _bs = SoalPeserta(
  id: 'b1',
  tipe: TipeSoal.bs,
  teks: 'Tentukan',
  pernyataan: [Opsi('p1', 'Pernyataan satu'), Opsi('p2', 'Pernyataan dua')],
);

Future<void> _pasang(WidgetTester tester, Widget anak) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(theme: buatTema(), home: Scaffold(body: SingleChildScrollView(child: anak))));
}

SoalPeserta _pilihan(List<String> isi, {TipeSoal tipe = TipeSoal.pg}) =>
    SoalPeserta(id: 'p1', tipe: tipe, teks: 'Pilih', opsi: [for (final (i, teks) in isi.indexed) Opsi('$i', teks)]);

SoalPeserta _pernyataan(List<String> isi) =>
    SoalPeserta(id: 'b1', tipe: TipeSoal.bs, teks: 'Tentukan', pernyataan: [for (final (i, teks) in isi.indexed) Opsi('$i', teks)]);

void main() {
  testWidgets('Benar/Salah: daerah sentuh tiap bulatan paling kecil 48 x 48', (tester) async {
    Object? jawaban;
    await _pasang(tester, InputJawaban(soal: _bs, jawaban: const <String, Object?>{}, onUbah: (j) => jawaban = j));
    final bulatan = find.byType(InkResponse);
    final jumlah = tester.widgetList(bulatan).length;
    expect(jumlah, greaterThanOrEqualTo(4));
    for (var i = 0; i < jumlah; i++) {
      final u = tester.getSize(bulatan.at(i));
      expect(u.shortestSide, greaterThanOrEqualTo(48));
    }
    // Menekan di tepi, di luar lingkaran 28 px yang terlihat.
    await tester.tapAt(tester.getCenter(bulatan.first) + const Offset(20, 0));
    expect(jawaban, isNotNull);
  });

  testWidgets('pembahasan Benar/Salah: jawaban keliru bertanda silang, kuncinya bertanda centang', (tester) async {
    final semantik = tester.ensureSemantics();
    await _pasang(tester, const InputJawaban(soal: _bs, jawaban: {'p1': true, 'p2': true}, kunci: {'p1': true, 'p2': false}));
    expect(find.byIcon(Icons.close), findsOneWidget);
    expect(find.byIcon(Icons.check), findsNWidgets(2), reason: 'p1 dijawab benar; p2 kuncinya "Salah"');
    expect(find.bySemanticsLabel(RegExp('jawabanmu salah')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('jawaban benar')), findsNWidgets(2));
    semantik.dispose();
  });

  testWidgets('isian angka yang belum terbaca diberi tahu dengan warna salah (A-221)', (tester) async {
    await _pasang(tester, InputJawaban(soal: const SoalPeserta(id: 'i1', tipe: TipeSoal.isian, teks: 'Berapa?', isianAngka: true), jawaban: null, onUbah: (_) {}));
    expect(find.text('Contoh: 12, 2,5, 3/4, atau 3 1/2'), findsOneWidget);
    Future<Color?> warna(String isi, String keterangan) async {
      await tester.enterText(find.byType(TextField), isi);
      await tester.pump();
      return tester.widget<Text>(find.textContaining(keterangan)).style?.color;
    }

    expect(await warna('dua', 'Belum terbaca sebagai angka. Tulis angkanya saja'), Warna.salah);
    expect(await warna('1.250', 'Terbaca sebagai 1250 atau 1,25.'), isNot(Warna.salah));
    expect(await warna('3 1/2', 'Terbaca sebagai 3,5.'), isNot(Warna.salah));
  });

  testWidgets('isian kata: papan ketik tidak mengganti jawaban, dan tidak ada keterangan angka (A-221)', (tester) async {
    await _pasang(tester, InputJawaban(soal: const SoalPeserta(id: 'i2', tipe: TipeSoal.isian, teks: 'Apa?'), jawaban: 'dua', onUbah: (_) {}));
    final kolom = tester.widget<TextField>(find.byType(TextField));
    expect((kolom.autocorrect, kolom.enableSuggestions), (false, false));
    expect(find.textContaining('terbaca'), findsNothing);
  });

  group('di layar 320 dengan teks dua kali', () {
    setUpAll(muatFontPortal);

    testWidgets('keterangan di bawah isian angka terbaca utuh', (tester) async {
      await _pasang(
        tester,
        // Jarak tepi yang sama dengan halaman pengerjaan.
        Padding(
          padding: const EdgeInsets.all(Jarak.s5),
          child: InputJawaban(soal: const SoalPeserta(id: 'i1', tipe: TipeSoal.isian, teks: 'Berapa?', isianAngka: true), jawaban: null, onUbah: (_) {}),
        ),
      );
      tester.view.physicalSize = const Size(320, 800);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      for (final isi in ['dua', '1.250', '1.250/3']) {
        await tester.enterText(find.byType(TextField), isi);
        await tester.pumpAndSettle();
        expect(paragraf(tester, find.textContaining(RegExp('^(Belum terbaca|Terbaca) '))).didExceedMaxLines, isFalse, reason: isi);
      }
    });
  });

  group('isi pilihan dan pernyataan (A-226)', () {
    setUpAll(muatFontPortal);

    testWidgets('yang mirip tanda daftar atau kutipan tampil apa adanya, jadi tidak ada pilihan yang kembar', (tester) async {
      const isi = ['> 5', '- 5', '+ 5', '5.', '2*3*4'];
      await _pasang(tester, InputJawaban(soal: _pilihan(isi), jawaban: null, onUbah: (_) {}));
      expect(teksDibangun(tester), {...isi, 'A', 'B', 'C', 'D', 'E'});
      await _pasang(tester, InputJawaban(soal: _pernyataan(isi), jawaban: null, onUbah: (_) {}));
      expect(teksDibangun(tester), {...isi, 'Pernyataan', 'Benar', 'Salah'});
    });

    testWidgets('persen di dalam rumus: tiga pilihan tampil sebagai tiga rumus berbeda', (tester) async {
      await _pasang(tester, InputJawaban(soal: _pilihan([r'$25%$', r'$5%$', r'$12% + 3$']), jawaban: null, onUbah: (_) {}));
      final lebar = [for (final k in kotakRumus(tester)) k.width.round()];
      expect(lebar, hasLength(3));
      expect(lebar.toSet(), hasLength(3), reason: '$lebar');
      expect(lebar.every((l) => l > 0), isTrue);
    });

    testWidgets('pembaca layar: rumus ikut ke nama tombol pilihannya, dalam bahasa Indonesia', (tester) async {
      final semantik = tester.ensureSemantics();
      await _pasang(tester, InputJawaban(soal: _pilihan(['satu', 'dua', r'$\frac{1}{4}$']), jawaban: null, onUbah: (_) {}));
      final tombol = find.semantics.byLabel(RegExp(r'^Pilihan C\s+1 per 4$'));
      expect(tombol, findsOne);
      final simpul = tombol.evaluate().single.getSemanticsData();
      expect(simpul.flagsCollection.isButton, isTrue);
      expect(simpul.hasAction(SemanticsAction.tap), isTrue);
      expect(find.semantics.byLabel(RegExp(r'over|^1$|^4$')), findsNothing);
      await _pasang(tester, const Konten(r'Luas $\frac{1}{4}$ cm', soal: true));
      expect(find.semantics.byLabel(RegExp(r'^Luas\s+1 per 4\s+cm$')), findsOne);
      semantik.dispose();
    });
  });

  test('rumus satu simbol selalu digambar dengan dua goresan', () {
    expect(Konten.rumusSelaluTampil('x'), startsWith('x'));
    expect(Konten.rumusSelaluTampil('x'), contains(r'\rule'));
    expect(Konten.rumusSelaluTampil(' '), ' ');
  });
}
