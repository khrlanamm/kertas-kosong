import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/tema.dart';
import 'package:portal/widget/bimbel/bersama/komponen_umum.dart';
import 'package:portal/widget/kartu_bagian.dart';
import 'package:portal/widget/kepala_halaman.dart';
import 'package:portal/widget/latar.dart';
import 'package:portal/widget/spanduk.dart';
import 'package:portal/widget/umum.dart';

/// Kontras dua warna menurut WCAG.
double kontras(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final terang = la > lb ? la : lb, gelap = la > lb ? lb : la;
  return (terang + 0.05) / (gelap + 0.05);
}

/// Widget bersama di bawah tema asli (`buatTema`): tidak meluap di ponsel sempit dengan teks dua kali lipat, dan semua tombol
/// punya sasaran sentuh minimal 48 dp.
void main() {
  Widget contoh() => SingleChildScrollView(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const KepalaHalaman(
          eyebrow: 'BAGIAN 1 DARI 8',
          judul: 'Halo, Sekar!',
          keterangan: 'Kelas A · Bimbel Ayo Kuliah 2027',
        ),
        KartuBagian(
          judul: 'Pertemuan berikutnya',
          ikon: Icons.event_outlined,
          keterangan: 'Penalaran Umum, Fase 1',
          penekanan: true,
          aksi: const Label('Terjadwal', nada: Nada.info),
          tautan: TextButton(
            onPressed: () {},
            child: const Text('Lihat jadwal'),
          ),
          jarakBawah: 16,
          child: const TeksStabilo(
            'Penalaran Umum dan Pengetahuan Kuantitatif',
          ),
        ),
        for (final n in Nada.values) ...[
          Spanduk(
            nada: n,
            judul: 'Judul ${n.name}',
            pesan:
                'Pesan untuk nada ${n.name} yang cukup panjang supaya terbungkus ke beberapa baris.',
            aksi: OutlinedButton(onPressed: () {}, child: const Text('Aksi')),
          ),
          const SizedBox(height: 8),
        ],
        const JudulBagian(
          'Jadwal terdekat',
          ikon: Icons.calendar_month_outlined,
          keterangan: 'Tujuh hari ke depan',
        ),
        GalatSebaris('Daftar slot belum bisa dimuat.', ulangi: () {}),
        const SizedBox(height: 120, child: Memuat(pesan: 'Memuat jadwal')),
        PesanGalat('Data gagal dimuat.', ulangi: () {}),
        Kosong(
          ikon: Icons.inbox_outlined,
          judul: 'Belum ada rekaman',
          pesan: 'Rekaman muncul di sini setelah kelas selesai.',
          aksi: FilledButton(
            onPressed: () {},
            child: const Text('Lihat jadwal'),
          ),
        ),
        const SizedBox(
          height: 80,
          child: LatarGarisBuku(child: SizedBox.expand()),
        ),
      ],
    ),
  );

  Future<void> pasang(WidgetTester tester, {double skala = 1}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buatTema(),
        home: MediaQuery.withClampedTextScaling(
          minScaleFactor: skala,
          maxScaleFactor: skala,
          child: Scaffold(body: contoh()),
        ),
      ),
    );
    await tester.pump();
  }

  for (final skala in [1.0, 2.0]) {
    testWidgets(
      'widget bersama tidak meluap di 390 dp dengan skala teks $skala',
      (tester) async {
        await pasang(tester, skala: skala);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('tombol di bawah tema punya sasaran sentuh minimal 48 dp', (
    tester,
  ) async {
    await pasang(tester);
    final tombol = find.byWidgetPredicate(
      (w) => w is ButtonStyleButton,
      skipOffstage: false,
    );
    expect(tombol, findsWidgets);
    for (final e in tombol.evaluate()) {
      final ukuran = (e.renderObject! as RenderBox).size;
      expect(
        ukuran.height,
        greaterThanOrEqualTo(48),
        reason: '${e.widget} tingginya ${ukuran.height}',
      );
      expect(
        ukuran.width,
        greaterThanOrEqualTo(48),
        reason: '${e.widget} lebarnya ${ukuran.width}',
      );
    }
  });

  group('penanda fokus papan ketik', () {
    tearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);

    final kendali = <String, Widget Function(FocusNode)>{
      'FilledButton': (f) => FilledButton(focusNode: f, onPressed: () {}, child: const Text('Kirim')),
      'ElevatedButton': (f) => ElevatedButton(focusNode: f, onPressed: () {}, child: const Text('Kirim')),
      'OutlinedButton': (f) => OutlinedButton(focusNode: f, onPressed: () {}, child: const Text('Kirim')),
      'TextButton': (f) => TextButton(focusNode: f, onPressed: () {}, child: const Text('Kirim')),
      'IconButton': (f) => IconButton(focusNode: f, onPressed: () {}, tooltip: 'Tutup', icon: const Icon(Icons.close)),
      'ChoiceChip': (f) => ChoiceChip(focusNode: f, selected: false, onSelected: (_) {}, label: const Text('Semua')),
      'FloatingActionButton.extended': (f) => FloatingActionButton.extended(focusNode: f, onPressed: () {}, icon: const Icon(Icons.add), label: const Text('Buat tryout')),
    };

    /// Garis tepi kendali [w] sebelum dan sesudah mendapat fokus.
    Future<(BorderSide, BorderSide)> garis(WidgetTester tester, Widget Function(FocusNode) w) async {
      final fokus = FocusNode();
      addTearDown(fokus.dispose);
      await tester.pumpWidget(MaterialApp(theme: buatTema(), home: Scaffold(body: Center(child: KeyedSubtree(key: const Key('kendali'), child: w(fokus))))));
      BorderSide baca() {
        final bahan = tester.widget<Material>(find.descendant(of: find.byKey(const Key('kendali')), matching: find.byType(Material)).first);
        return (bahan.shape! as OutlinedBorder).side;
      }

      final biasa = baca();
      fokus.requestFocus();
      await tester.pumpAndSettle();
      expect(fokus.hasPrimaryFocus, isTrue);
      return (biasa, baca());
    }

    for (final e in kendali.entries) {
      testWidgets('${e.key}: garis tebal di luar tepinya saat difokus lewat papan ketik', (tester) async {
        FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
        final (biasa, fokus) = await garis(tester, e.value);
        expect(biasa.width, lessThan(2), reason: 'garis biasanya tidak berubah');
        expect(fokus.width, 3);
        expect(fokus.color, Warna.tinta950);
        expect(fokus.strokeAlign, BorderSide.strokeAlignOutside, reason: 'terlihat di atas latar halaman, bukan di atas warna tombolnya');
      });

      testWidgets('${e.key}: tanpa garis tebal di layar sentuh', (tester) async {
        FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTouch;
        final (biasa, fokus) = await garis(tester, e.value);
        expect(fokus, biasa);
      });
    }

    /// Warna latar dan teks satu ruas tombol bersambung sebelum dan sesudah mendapat fokus.
    Future<((Color, Color), (Color, Color))> warnaRuas(WidgetTester tester, String ruas) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buatTema(),
          home: Scaffold(
            body: Center(
              child: SegmentedButton<int>(
                segments: const [ButtonSegment(value: 0, label: Text('Info')), ButtonSegment(value: 1, label: Text('Formulir'))],
                selected: const {0},
                onSelectionChanged: (_) {},
              ),
            ),
          ),
        ),
      );
      (Color, Color) baca() {
        final bahan = tester.widget<Material>(find.ancestor(of: find.text(ruas), matching: find.byType(Material)).first);
        return (bahan.color ?? Colors.transparent, tester.renderObject<RenderParagraph>(find.descendant(of: find.text(ruas), matching: find.byType(RichText))).text.style!.color!);
      }

      final biasa = baca();
      Focus.of(tester.element(find.text(ruas))).requestFocus();
      await tester.pumpAndSettle();
      return (biasa, baca());
    }

    for (final ruas in ['Info', 'Formulir']) {
      testWidgets('SegmentedButton, ruas $ruas: latarnya berganti tegas saat difokus lewat papan ketik', (tester) async {
        FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
        final ((latarBiasa, _), (latarFokus, teksFokus)) = await warnaRuas(tester, ruas);
        // Ruas yang tidak dipilih tembus ke latar halaman.
        expect(kontras(latarFokus, latarBiasa.a == 0 ? Warna.kertas : latarBiasa), greaterThanOrEqualTo(3), reason: 'garis tepinya milik semua ruas bersama, jadi penandanya latar');
        expect(kontras(teksFokus, latarFokus), greaterThanOrEqualTo(4.5));
      });

      testWidgets('SegmentedButton, ruas $ruas: tidak berubah di layar sentuh', (tester) async {
        FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTouch;
        final (biasa, fokus) = await warnaRuas(tester, ruas);
        expect(fokus, biasa);
      });
    }

    testWidgets('butir menu: fokusnya mengikuti tetikus, jadi tanpa garis tebal', (tester) async {
      FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
      await tester.pumpWidget(
        MaterialApp(
          theme: buatTema(),
          home: Scaffold(
            body: MenuAnchor(
              menuChildren: [
                for (final t in ['Semua', 'Bimbel']) MenuItemButton(onPressed: () {}, child: Text(t)),
              ],
              builder: (context, menu, _) => TextButton(onPressed: menu.open, child: const Text('Program')),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Program'));
      await tester.pumpAndSettle();
      final tetikus = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(tetikus.removePointer);
      await tetikus.addPointer(location: Offset.zero);
      await tetikus.moveTo(tester.getCenter(find.text('Bimbel')));
      await tester.pumpAndSettle();
      expect(Focus.of(tester.element(find.text('Bimbel'))).hasPrimaryFocus, isTrue, reason: 'menu memberi fokus ke butir yang dilewati');
      final bahan = tester.widget<Material>(find.ancestor(of: find.text('Bimbel'), matching: find.byType(Material)).first);
      expect((bahan.shape! as OutlinedBorder).side, BorderSide.none);
    });
  });

  test('teks tiap nada berkontras minimal 4,5:1 di atas latarnya', () {
    for (final n in Nada.values) {
      expect(
        kontras(n.teks, n.latar),
        greaterThanOrEqualTo(4.5),
        reason: n.name,
      );
      expect(
        kontras(n.ikon, n.latar),
        greaterThanOrEqualTo(3),
        reason: '${n.name} ikon',
      );
    }
    expect(kontras(Warna.teksRedup, Warna.kertas), greaterThanOrEqualTo(4.5));
    expect(kontras(Warna.garisTegas, Colors.white), greaterThanOrEqualTo(2.9));
  });
}
