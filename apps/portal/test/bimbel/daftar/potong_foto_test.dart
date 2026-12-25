import 'dart:typed_data';

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/tema.dart' show buatTema;
import 'package:portal/util/bimbel/gambar.dart' show FotoSiap;
import 'package:portal/util/bimbel/potong_persegi.dart';
import 'package:portal/widget/bimbel/potong_foto.dart';

import '../bantu/fixture_bimbel.dart' show muatFontPortal;

// Dialog "Potong foto": potongan awal, Batal, perbesar dengan slider dan tombolnya, geser dengan seret dan tombol panah, info
// ukuran hasil, peringatan foto kecil, dan ponsel kecil dengan teks besar. Gambar uji tidak bisa didekode (bukan gambar
// sungguhan); dialog tidak bergantung pada itu.

final Uint8List _bukanGambar = Uint8List.fromList([0xff, 0xd8, 0xff, 0xe0, 1, 2, 3, 4]);

/// Hasil dialog: belum selesai, atau selesai dengan potongan (null = Batal).
class _Hasil {
  bool selesai = false;
  Potongan? potong;
}

Future<_Hasil> _buka(
  WidgetTester tester, {
  int lebar = 400,
  int tinggi = 300,
  int? sisiTerpendek = 3024,
  Size layar = const Size(390, 844),
  double skala = 1,
}) async {
  tester.view.physicalSize = layar;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final hasil = _Hasil();
  final FotoSiap pratinjau = (bytes: _bukanGambar, lebar: lebar, tinggi: tinggi, tipe: 'image/jpeg');
  await tester.pumpWidget(
    MaterialApp(
      theme: buatTema(),
      builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(skala)), child: child!),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              hasil.potong = await tampilkanPotongFoto(context, pratinjau: pratinjau, sisiTerpendek: sisiTerpendek);
              hasil.selesai = true;
            },
            child: const Text('buka'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('buka'));
  await tester.pumpAndSettle();
  return hasil;
}

Finder get _area => find.byKey(const ValueKey('area-potong-foto'));
Finder get _slider => find.byKey(const ValueKey('perbesar-potong-foto'));
bool _aktif(WidgetTester tester, String kunci) => tester.widget<IconButton>(find.byKey(ValueKey(kunci))).onPressed != null;
String get _teksHasil => (find.byKey(const ValueKey('hasil-potong-foto')).evaluate().single.widget as Text).data!;

Future<void> _pakai(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('pakai-potong-foto')));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(muatFontPortal);

  testWidgets('tampil dengan panduan; Pakai foto tanpa diubah mengembalikan persegi terbesar di tengah', (tester) async {
    final h = await _buka(tester);
    expect(find.text('Potong foto'), findsOneWidget);
    expect(find.textContaining('sisakan ruang di atas kepala'), findsOneWidget);
    expect(_teksHasil, 'Hasil: 1080 x 1080 piksel');
    expect(find.byKey(const ValueKey('peringatan-foto-kecil')), findsNothing);
    await _pakai(tester);
    expect(h.selesai, isTrue);
    expect(h.potong, persegiAwal(400, 300));
  });

  testWidgets('Batal mengembalikan null', (tester) async {
    final h = await _buka(tester);
    await tester.tap(find.byKey(const ValueKey('batal-potong-foto')));
    await tester.pumpAndSettle();
    expect(h.selesai, isTrue);
    expect(h.potong, isNull);
  });

  testWidgets('perbesar 2 kali dengan slider: sisi setengah, tengah tetap, hasil dari 1512 piksel tetap 1080', (tester) async {
    final h = await _buka(tester);
    tester.widget<Slider>(_slider).onChanged!(2);
    await tester.pumpAndSettle();
    expect(_teksHasil, 'Hasil: 1080 x 1080 piksel');
    await _pakai(tester);
    expect(h.potong!.sisi, closeTo(0.5, 1e-9));
    // Tengah persegi awal (200, 150) tetap; persegi 150 berpusat di sana.
    expect(h.potong!.x, closeTo((200 - 75) / 400, 1e-9));
    expect(h.potong!.y, closeTo((150 - 75) / 300, 1e-9));
  });

  testWidgets('seret ke kiri: potongan bergeser ke kanan dan tetap di dalam gambar', (tester) async {
    final h = await _buka(tester);
    tester.widget<Slider>(_slider).onChanged!(2);
    await tester.pumpAndSettle();
    await tester.drag(_area, const Offset(-60, 0));
    await tester.pumpAndSettle();
    await tester.drag(_area, const Offset(-5000, -5000));
    await tester.pumpAndSettle();
    await _pakai(tester);
    // Sudah mentok di kanan bawah.
    expect(h.potong!.x, closeTo((400 - 150) / 400, 1e-9));
    expect(h.potong!.y, closeTo((300 - 150) / 300, 1e-9));
  });

  testWidgets('foto kecil: tidak bisa diperbesar, hasil tidak diperbesar, dan ada peringatan', (tester) async {
    await _buka(tester, sisiTerpendek: 300);
    expect(_teksHasil, 'Hasil: 300 x 300 piksel');
    expect(find.byKey(const ValueKey('peringatan-foto-kecil')), findsOneWidget);
    expect(tester.widget<Slider>(_slider).onChanged, isNull);
    expect(_aktif(tester, 'perkecil-foto'), isFalse);
    expect(_aktif(tester, 'tambah-besar-foto'), isFalse);
  });

  testWidgets('tombol Perbesar dan Perkecil mengubah perbesaran satu langkah, dan mati di ujungnya', (tester) async {
    final h = await _buka(tester, sisiTerpendek: 480); // paling besar 1,5 kali
    expect(_aktif(tester, 'perkecil-foto'), isFalse);
    await tester.tap(find.byTooltip('Perbesar'));
    await tester.pumpAndSettle();
    expect(_aktif(tester, 'perkecil-foto'), isTrue);
    expect(_aktif(tester, 'tambah-besar-foto'), isTrue);
    await tester.tap(find.byTooltip('Perbesar'));
    await tester.pumpAndSettle();
    expect(_aktif(tester, 'tambah-besar-foto'), isFalse);
    expect(tester.widget<Slider>(_slider).value, closeTo(1.5, 1e-9));
    await tester.tap(find.byTooltip('Perkecil'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Perbesar'));
    await tester.pumpAndSettle();
    await _pakai(tester);
    expect(h.potong!.sisi, closeTo(1 / 1.5, 1e-9));
  });

  testWidgets('tombol panah menggeser foto seperti menyeretnya, tanpa memindahkan fokus', (tester) async {
    final h = await _buka(tester);
    tester.widget<Slider>(_slider).onChanged!(2);
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(_area),
      isSemantics(
        label: 'Area potong foto. Seret atau tekan tombol panah untuk menggeser, cubit atau gulir untuk memperbesar.',
        isFocusable: true,
      ),
    );
    // Menyentuh area sudah cukup untuk memakai tombol panah.
    await tester.tap(_area);
    await tester.pumpAndSettle();
    final fokus = FocusManager.instance.primaryFocus;
    for (final (tombol, kali) in [(LogicalKeyboardKey.arrowRight, 3), (LogicalKeyboardKey.arrowUp, 2)]) {
      for (var i = 0; i < kali; i++) {
        await tester.sendKeyEvent(tombol);
      }
    }
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus, same(fokus));
    await _pakai(tester);
    // Foto ikut arah panah: potongannya bergeser ke arah sebaliknya, 5% sisi potongan (150 piksel) tiap tekanan.
    expect(h.potong!.x, closeTo((200 - 75 - 3 * 7.5) / 400, 1e-9));
    expect(h.potong!.y, closeTo((150 - 75 + 2 * 7.5) / 300, 1e-9));
  });

  testWidgets('menahan tombol panah berhenti di tepi foto', (tester) async {
    final h = await _buka(tester);
    await tester.tap(_area);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowLeft);
    for (var i = 0; i < 40; i++) {
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowLeft);
    }
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    await _pakai(tester);
    expect(h.potong!.x, closeTo((400 - 300) / 400, 1e-9));
  });

  group('ponsel kecil dan teks besar', () {
    for (final (layar, skala) in const [
      (Size(360, 640), 1.0),
      (Size(360, 640), 1.3),
      (Size(360, 640), 1.5),
      (Size(360, 640), 2.0),
      (Size(320, 460), 1.0),
      (Size(320, 460), 2.0),
      (Size(320, 568), 1.0),
      (Size(320, 568), 2.0),
      (Size(844, 390), 1.0),
    ]) {
      for (final kecil in [false, true]) {
        testWidgets('${layar.width.round()}x${layar.height.round()}, teks $skala${kecil ? ', foto kecil' : ''}: muat, kedua tombol bisa ditekan', (tester) async {
          // Foto tegak, supaya potongannya bisa digeser ke atas dan ke bawah.
          Future<_Hasil> buka() => kecil
              ? _buka(tester, lebar: 80, tinggi: 80, sisiTerpendek: 80, layar: layar, skala: skala)
              : _buka(tester, lebar: 300, tinggi: 400, layar: layar, skala: skala);
          final h = await buka();
          expect(tester.takeException(), isNull);
          final kotak = tester.getRect(find.descendant(of: find.byType(Dialog), matching: find.byType(Material)).first);
          for (final kunci in ['batal-potong-foto', 'pakai-potong-foto']) {
            final tombol = tester.getRect(find.byKey(ValueKey(kunci)));
            expect(kotak.expandToInclude(tombol), kotak, reason: '$kunci $tombol keluar dari dialog $kotak');
          }
          expect(find.descendant(of: find.byType(SingleChildScrollView), matching: _area), findsNothing, reason: 'gulir bertabrakan dengan seret');
          expect(tester.getSize(_area).width, greaterThan(110), reason: 'wajah dan garis bantunya masih terlihat');
          await tester.drag(_area, const Offset(0, -40));
          await tester.pumpAndSettle();
          await _pakai(tester);
          expect(h.selesai, isTrue);
          expect(h.potong!.y, kecil ? 0 : greaterThan(persegiAwal(300, 400).y));
        });
      }
    }

    testWidgets('390x844: area foto tetap selebar dialog', (tester) async {
      await _buka(tester);
      expect(tester.getSize(_area), const Size.square(318));
    });
  });

  testWidgets('ukuran berkas asli tidak diketahui: hasil dihitung dari pratinjau', (tester) async {
    await _buka(tester, lebar: 1600, tinggi: 1200, sisiTerpendek: null);
    expect(_teksHasil, 'Hasil: 1080 x 1080 piksel');
  });

  testWidgets('pratinjau tanpa ukuran dan header tak terbaca: FormatException', (tester) async {
    late Object galat;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () {
              try {
                tampilkanPotongFoto(context, pratinjau: (bytes: _bukanGambar, lebar: 0, tinggi: 0, tipe: 'image/jpeg'));
              } catch (e) {
                galat = e;
              }
            },
            child: const Text('buka'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('buka'));
    await tester.pump();
    expect(galat, isA<FormatException>().having((e) => e.message, 'pesan', pesanUkuranTakTerbaca));
  });
}
