import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/util/teks_rumus.dart';
import 'package:portal/widget/konten.dart';
import 'package:portal/widget/rumus_lebar.dart';
import 'package:val_latex_flutter/val_latex_flutter.dart' show LayoutOptions, MathLayout, MathTextFonts, layoutFormula, mathShaperFor, parseLatex;

import '../bimbel/bantu/fixture_bimbel.dart' show muatFontPortal;
import 'bantu_konten.dart';

// Rumus yang lebih lebar daripada kolomnya: dilipat, dikecilkan, atau digeser, tidak pernah terpotong (A-226).

/// Rumus soal 520 px dan pilihan 280 px, sedangkan kolomnya di ponsel 206 sampai 350 px.
const _rumusSoal = r'f(x)=\frac{2x^3-5x^2+7x-11}{x^2+3x+2}+\sqrt{x^4+2x^2+1}-\log_2(8x+16)';
const _rumusPilihan = r'\frac{5}{7}\sqrt{14}+\frac{3}{8}\sqrt{21}-\frac{11}{13}\sqrt{35}+2\pi r^2';

/// Satu pecahan panjang: tidak punya tempat melipat.
const _pecahan = r'\frac{12x^5+9x^4+2x^3-5x^2+7x-11}{x^2+3x+2}';

const _matriks = r'\begin{pmatrix} 1.250.000 & 2.500.000 & 3.750.000 & 5.000.000 \\ 1 & 2 & 3 & 4 \end{pmatrix}';

MathLayout _utuh(String tex) => layoutFormula(
  parseLatex(tex, options: opsiUrai),
  options: const LayoutOptions(displayMode: true),
  shaper: mathShaperFor(MathTextFonts.latinModern),
);

Future<void> _pasang(WidgetTester tester, Widget isi, {double? kolom, double skala = 1}) async {
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(skala)), child: child!),
      home: Scaffold(
        body: SingleChildScrollView(
          child: Align(alignment: Alignment.topLeft, child: SizedBox(width: kolom, child: isi)),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  setUpAll(muatFontPortal);

  group('potonganRumus', () {
    test('rumus panjang dipotong di tempat yang boleh dilipat, tanpa mengubah lebar keseluruhannya', () {
      final potongan = potonganRumus(_rumusSoal)!;
      expect(potongan, hasLength(4));
      final jumlah = potongan.fold(0.0, (j, p) => j + p.width);
      expect(jumlah, closeTo(_utuh(_rumusSoal).width, 0.01));
      for (final p in [...potongan, ...potonganRumus(_rumusPilihan)!]) {
        expect(p.width, lessThanOrEqualTo(10.7), reason: 'muat di kolom pilihan jawaban di layar 320 px');
        expect(p.items.length, greaterThanOrEqualTo(2), reason: 'browser membuang gambar yang hanya berisi satu goresan');
      }
    });

    test('persen di rumus panjang tidak membuang potongan sesudahnya', () {
      const persen = r'100% - 25% = 75% + 10% - 5% + 3% - 2% + 40%';
      final potongan = potonganRumus(persen)!;
      expect(potongan.fold(0.0, (j, p) => j + p.width), closeTo(_utuh(persen.replaceAll('%', r'\%')).width, 0.01));
    });

    test('tampil utuh: rumus pendek, satu pecahan, yang gagal diurai, bernomor, dan beberapa baris', () {
      for (final tex in [
        'x>0',
        r'\frac{1}{2}',
        _pecahan,
        r'\tidakada{x} + a + b + c + d + e + f + g + h + i + j',
        r'a + b + c + d + e + f + g + h + i + j \tag{1}',
        r'a + b + c + d + e + f \\ g + h + i + j + k + l',
        _matriks,
        '',
      ]) {
        expect(potonganRumus(tex), isNull, reason: tex);
      }
    });
  });

  group('rumus di dalam kalimat', () {
    for (final kolom in const [350.0, 276.0, 246.0, 206.0]) {
      for (final skala in const [1.0, 2.0]) {
        testWidgets('tidak melewati tepi kolom ${kolom.toInt()} px, skala $skala', (tester) async {
          for (final rumus in [_rumusSoal, _rumusPilihan, _pecahan]) {
            await _pasang(tester, Konten('Diketahui fungsi \$$rumus\$ untuk semua bilangan.', soal: true), kolom: kolom, skala: skala);
            expect(tester.takeException(), isNull, reason: rumus);
            periksaRumusMuat(tester, reason: rumus);
            expect(geserMendatar, findsNothing, reason: rumus);
            expect(gayaTeks(tester, 'Diketahui').fontSize, 16, reason: 'ukuran kata biasa tidak ikut mengecil');
          }
        });
      }
    }

    testWidgets('yang muat tampil dalam satu baris dengan lebar yang sama', (tester) async {
      await _pasang(tester, const Konten('Nilai \$$_rumusSoal\$', soal: true), kolom: 700);
      final kotak = kotakRumus(tester);
      expect(kotak, hasLength(4));
      expect(kotak.last.right - kotak.first.left, closeTo(_utuh(_rumusSoal).width * 19.2, 4));
      for (var i = 1; i < kotak.length; i++) {
        expect(kotak[i].left, closeTo(kotak[i - 1].right, 1), reason: 'potongan ke-$i menyambung');
      }
    });

    testWidgets('pecahan yang mengecil tetap duduk di garis dasar barisnya', (tester) async {
      await _pasang(tester, const Konten('\$$_pecahan\$ lalu', soal: true), kolom: 206);
      final utuh = _utuh(_pecahan);
      final rumus = kotakRumus(tester).single;
      final skala = rumus.width / (utuh.width * 19.2);
      expect(skala, lessThan(0.8), reason: 'pecahannya memang lebih lebar daripada kolomnya');
      final paragraf = tester.renderObject<RenderParagraph>(find.textContaining('lalu', findRichText: true).last);
      final garis = paragraf.localToGlobal(Offset.zero).dy + paragraf.getDryBaseline(paragraf.constraints, TextBaseline.alphabetic)!;
      expect(rumus.top + utuh.height * 19.2 * skala, closeTo(garis, 1));
      expect(paragraf.size, paragraf.getDryLayout(paragraf.constraints), reason: 'garis dasar saat ditata sama dengan saat diukur');
    });

    testWidgets('teks tebal: rumusnya tetap utuh dan muat', (tester) async {
      await _pasang(tester, const Konten('**Diketahui \$$_rumusSoal\$ itu**', soal: true), kolom: 246);
      expect(tester.takeException(), isNull);
      expect(rumusDi(), findsOneWidget);
      periksaRumusMuat(tester);
    });
  });

  testWidgets('MuatLebar: garis dasar ikut mengecil bersama isinya', (tester) async {
    Future<double> garisDasar(double lebar) async {
      await _pasang(
        tester,
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            const Text('x', style: TextStyle(fontSize: 16)),
            SizedBox(width: lebar, child: const MuatLebar(child: Text('rumus lebar', style: TextStyle(fontSize: 40)))),
          ],
        ),
      );
      double dasar(String teks) {
        final kotak = tester.renderObject<RenderParagraph>(find.descendant(of: find.text(teks), matching: find.byType(RichText)));
        return kotak.getDryBaseline(const BoxConstraints(), TextBaseline.alphabetic)!;
      }

      final x = tester.getRect(find.text('x'));
      final rumus = tester.getRect(find.text('rumus lebar'));
      final skala = rumus.height / tester.getSize(find.text('rumus lebar')).height;
      expect(rumus.top + dasar('rumus lebar') * skala, closeTo(x.top + dasar('x'), 0.5), reason: 'lebar $lebar');
      return skala;
    }

    expect(await garisDasar(700), 1, reason: 'yang muat tidak diperbesar atau diperkecil');
    expect(await garisDasar(200), lessThan(0.6));
  });

  group('rumus di baris sendiri', () {
    testWidgets('dilipat bila bisa, tanpa penggulung yang memotong tepi atasnya', (tester) async {
      await _pasang(tester, const Konten('\$\$$_rumusSoal\$\$', soal: true), kolom: 288);
      expect(tester.takeException(), isNull);
      expect(geserMendatar, findsNothing);
      expect(kotakRumus(tester), hasLength(4));
      periksaRumusMuat(tester);
    });

    testWidgets('matriks yang lebih lebar daripada layar bisa digeser sampai ujung, dengan batang gulir yang tampak', (tester) async {
      await _pasang(tester, const Konten('\$\$$_matriks\$\$', soal: true), kolom: 288);
      expect(tester.takeException(), isNull);
      final batang = tester.widget<Scrollbar>(find.byType(Scrollbar));
      expect(batang.thumbVisibility, isTrue);
      final posisi = batang.controller!.position;
      expect(posisi.maxScrollExtent, greaterThan(0));
      final penggulung = tester.getRect(geserMendatar);
      expect(kotakRumus(tester).single.top - penggulung.top, greaterThanOrEqualTo(6), reason: 'goresan pangkat menonjol di atas kotak rumusnya');
      await tester.drag(geserMendatar, const Offset(-900, 0));
      await tester.pumpAndSettle();
      expect(posisi.pixels, posisi.maxScrollExtent);
      expect(kotakRumus(tester).single.right, lessThanOrEqualTo(penggulung.right + 0.5));
    });

    testWidgets('rumus pendek tidak bisa digeser, jadi tidak berbatang gulir', (tester) async {
      await _pasang(tester, const Konten(r'$$x^2$$', soal: true), kolom: 288);
      expect(tester.widget<Scrollbar>(find.byType(Scrollbar)).controller!.position.maxScrollExtent, 0);
    });
  });

  testWidgets('di dalam dialog, yang menanyakan lebar isinya lebih dulu', (tester) async {
    for (final skala in const [1.0, 2.0]) {
      await _pasang(tester, const SizedBox(), skala: skala);
      showDialog<void>(
        context: tester.element(find.byType(Scaffold)),
        builder: (_) => const AlertDialog(
          content: SingleChildScrollView(child: Konten('Rumus \$$_rumusSoal\$ dan \$$_pecahan\$.\n\n\$\$$_rumusSoal\$\$\n\n\$\$$_matriks\$\$\n\n| a |\n|---|\n| \$$_pecahan\$ |')),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'skala $skala');
      expect(rumusDi(), findsWidgets);
    }
  });
}
