import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/util/bimbel/gambar.dart' show FotoSiap;
import 'package:portal/util/bimbel/potong_persegi.dart';
import 'package:portal/widget/bimbel/potong_foto.dart';

// Dialog "Potong foto": potongan awal, Batal, perbesar dengan slider, geser dengan seret, info ukuran hasil, dan
// peringatan foto kecil. Gambar uji tidak bisa didekode (bukan gambar sungguhan); dialog tidak bergantung pada itu.

final Uint8List _bukanGambar = Uint8List.fromList([0xff, 0xd8, 0xff, 0xe0, 1, 2, 3, 4]);

/// Hasil dialog: belum selesai, atau selesai dengan potongan (null = Batal).
class _Hasil {
  bool selesai = false;
  Potongan? potong;
}

Future<_Hasil> _buka(WidgetTester tester, {int lebar = 400, int tinggi = 300, int? sisiTerpendek = 3024}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final hasil = _Hasil();
  final FotoSiap pratinjau = (bytes: _bukanGambar, lebar: lebar, tinggi: tinggi, tipe: 'image/jpeg');
  await tester.pumpWidget(
    MaterialApp(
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

Finder get _slider => find.byKey(const ValueKey('perbesar-potong-foto'));
String get _teksHasil => (find.byKey(const ValueKey('hasil-potong-foto')).evaluate().single.widget as Text).data!;

Future<void> _pakai(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('pakai-potong-foto')));
  await tester.pumpAndSettle();
}

void main() {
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
    await tester.drag(find.byKey(const ValueKey('area-potong-foto')), const Offset(-60, 0));
    await tester.pumpAndSettle();
    await tester.drag(find.byKey(const ValueKey('area-potong-foto')), const Offset(-5000, -5000));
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
