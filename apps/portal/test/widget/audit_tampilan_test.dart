import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:material_ui/material_ui.dart';
import 'package:portal/halaman/bimbel/daftar/form/kolom.dart' show KotakSetuju;
import 'package:portal/tema.dart';
import 'package:portal/util/bimbel/riwayat_poin.dart' show judulMemuatTempat;
import 'package:portal/widget/bimbel/bersama/komponen_umum.dart' show BarisFilter;
import 'package:portal/widget/konten.dart';
import 'package:portal/widget/umum.dart';

// Regresi dari audit ujung ke ujung Desember 2026 (docs/audit-e2e-2026-12.md).

Future<void> _pasang(WidgetTester tester, Widget isi, {double lebar = 390, double tinggi = 844}) async {
  tester.view.physicalSize = Size(lebar, tinggi);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(theme: buatTema(), home: isi));
  await tester.pump();
}

void main() {
  testWidgets('persetujuan: pesan galat hilang pada centang yang terakhir', (tester) async {
    final kunci = GlobalKey<FormState>();
    var nilai = false;
    await _pasang(
      tester,
      Scaffold(
        body: Form(
          key: kunci,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          child: StatefulBuilder(
            builder: (context, setState) => KotakSetuju(
              judul: 'Aku menyetujui kontrak belajar',
              teks: 'Isi kontrak.',
              nilai: nilai,
              padaUbah: (v) => setState(() => nilai = v),
            ),
          ),
        ),
      ),
    );
    kunci.currentState!.validate();
    await tester.pump();
    expect(find.text('Semua persetujuan wajib dicentang.'), findsOneWidget);

    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
    expect(find.text('Semua persetujuan wajib dicentang.'), findsNothing);
  });

  testWidgets('keadaan kosong setinggi isinya, bukan setinggi halaman', (tester) async {
    await _pasang(tester, const Scaffold(body: Kosong(ikon: Icons.lock_outline, judul: 'Halaman ini untuk tentor', pesan: 'Akunmu bukan tentor.')));
    expect(tester.getSize(find.byType(Card)).height, lessThan(320));
    expect(tester.getSize(find.byType(Card)).width, 390);
  });

  group('judul bilah atas', () {
    Widget halaman(String judul) => Scaffold(
      appBar: AppBar(
        leading: const BackButton(),
        title: JudulBilah(judul),
        actions: const [SizedBox(width: 48), SizedBox(width: 60)],
      ),
    );

    testWidgets('judul pendek tetap satu baris dengan gaya biasa', (tester) async {
      await _pasang(tester, halaman('Kabar'));
      expect(tester.widget<Text>(find.text('Kabar')).maxLines, isNull);
    });

    for (final judul in ['Daftar sebagai Fasilitator', 'Seminar Ayo Kuliah 2027']) {
      testWidgets('"$judul" tidak terpotong di 390 dp', (tester) async {
        await _pasang(tester, halaman(judul));
        final paragraf = tester.renderObject<RenderParagraph>(find.descendant(of: find.text(judul), matching: find.byType(RichText)));
        expect(paragraf.didExceedMaxLines, isFalse);
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('empat filter tidak menyisakan satu di baris terakhir', (tester) async {
    await _pasang(
      tester,
      Scaffold(
        body: Center(
          child: SizedBox(width: 760, child: BarisFilter(anak: [for (var i = 0; i < 4; i++) SizedBox(key: ValueKey('f$i'), height: 48)])),
        ),
      ),
      lebar: 1440,
    );
    double atas(int i) => tester.getTopLeft(find.byKey(ValueKey('f$i'))).dy;
    expect(atas(1), atas(0));
    expect(atas(2), greaterThan(atas(0)));
    expect(atas(3), atas(2));
  });

  testWidgets('judul Markdown tidak lebih besar daripada judul halaman', (tester) async {
    await _pasang(tester, const Scaffold(body: Konten('# Satu\n\n## Dua\n\n### Tiga\n\nisi')));
    final batas = buatTema().textTheme.titleLarge!.fontSize!;
    for (final teks in tester.widgetList<RichText>(find.byType(RichText))) {
      teks.text.visitChildren((s) {
        if (s is TextSpan && s.style?.fontSize != null) expect(s.style!.fontSize, lessThanOrEqualTo(batas), reason: s.toPlainText());
        return true;
      });
    }
  });

  test('judul pertemuan yang sudah memuat fase dan kelas dikenali', () {
    expect(judulMemuatTempat('LBE Fase 1 Kelas A', fase: 1, kelas: 'A'), isTrue);
    expect(judulMemuatTempat('LBE Fase 10 Kelas A', fase: 1, kelas: 'A'), isFalse);
    expect(judulMemuatTempat('LBE Fase 1 Kelas AB', fase: 1, kelas: 'A'), isFalse);
    expect(judulMemuatTempat('Silogisme', fase: 1, kelas: 'A'), isFalse);
    expect(judulMemuatTempat('Fase 1', fase: 1, kelas: null), isFalse);
  });

  test('judul bawaan dengan nama fase buatan admin juga memuat tempatnya', () {
    expect(judulMemuatTempat('PU Pendalaman Kelas A', fase: 2, namaFase: 'Pendalaman', kelas: 'A'), isTrue);
    expect(judulMemuatTempat('PU Tahap 2 (Drill) Kelas A', fase: 2, namaFase: 'Tahap 2 (Drill)', kelas: 'A'), isTrue);
    expect(judulMemuatTempat('PU Fase 2 Kelas A', fase: 2, namaFase: 'Pendalaman', kelas: 'A'), isTrue, reason: 'judul lama masih menyebut nomornya');
    expect(judulMemuatTempat('PU Pendalaman Kelas A', fase: 3, namaFase: 'Simulasi', kelas: 'A'), isFalse);
    expect(judulMemuatTempat('PU Pendalaman Kelas A', fase: 2, namaFase: 'Dalam', kelas: 'A'), isFalse, reason: 'hanya sebagian kata');
    expect(judulMemuatTempat('PU Pendalaman Kelas AB', fase: 2, namaFase: 'Pendalaman', kelas: 'A'), isFalse);
    expect(judulMemuatTempat('Silogisme Kelas A', fase: 2, namaFase: '', kelas: 'A'), isFalse);
  });
}
