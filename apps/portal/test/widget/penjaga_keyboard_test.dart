import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/widget/penjaga_keyboard.dart';

import '../bimbel/rute/bantu_rute.dart';

// Safari iOS mengirim satu perubahan ukuran saat keyboard muncul. Dialog baru mengecil sesudah EditableText memeriksa posisi
// kolomnya, jadi kolom di bagian bawah dialog tertutup keyboard. PenjagaKeyboard memeriksa sekali lagi sesudah jeda.

const _tinggiLayar = 844.0;
const _keyboard = 400.0;

Future<void> _bukaDialog(WidgetTester tester, {required bool penjaga}) async {
  aturLayar(tester, 390, _tinggiLayar);
  addTearDown(tester.view.resetViewInsets);
  Widget app(BuildContext context, Widget? child) => penjaga ? PenjagaKeyboard(child: child!) : child!;
  await tester.pumpWidget(
    MaterialApp(
      builder: app,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: FilledButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => AlertDialog(
                  scrollable: true,
                  title: const Text('Program baru'),
                  content: const Column(
                    children: [
                      SizedBox(height: 320, child: Placeholder()),
                      TextField(decoration: InputDecoration(labelText: 'Judul')),
                    ],
                  ),
                  actions: [TextButton(onPressed: () {}, child: const Text('Buat'))],
                ),
              ),
              child: const Text('Buka'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Buka'));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(TextField, 'Judul'));
  await tester.pumpAndSettle();
  // Satu perubahan ukuran, seperti Safari iOS.
  tester.view.viewInsets = const FakeViewPadding(bottom: _keyboard);
  await tester.pump();
  await tester.pumpAndSettle(const Duration(milliseconds: 50));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pumpAndSettle();
}

/// Bagian kolom yang tampil di dalam area gulir dialog dan di atas keyboard.
bool _kolomTerlihat(WidgetTester tester) {
  final kolom = tester.getRect(find.byType(EditableText));
  final area = tester.getRect(find.descendant(of: find.byType(AlertDialog), matching: find.byType(Scrollable)).first);
  return kolom.bottom <= area.bottom + 0.5 && kolom.bottom <= _tinggiLayar - _keyboard;
}

/// Halaman panjang dengan satu kolom teks di antara dua ruang kosong, digulir lewat [gulir].
Future<void> _pasangPanjang(WidgetTester tester, {required ScrollController gulir, required TextEditingController isi, required FocusNode fokus, bool malas = false}) async {
  aturLayar(tester, 390, _tinggiLayar);
  final anak = [
    const SizedBox(height: 600),
    TextField(key: const ValueKey('kolom'), controller: isi, focusNode: fokus, minLines: 3, maxLines: 3),
    const SizedBox(height: 3000),
  ];
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => PenjagaKeyboard(child: child!),
      home: Scaffold(
        body: malas ? ListView(controller: gulir, children: anak) : SingleChildScrollView(controller: gulir, child: Column(children: anak)),
      ),
    ),
  );
  await tester.enterText(find.byType(TextField), 'Isian yang baru diketik');
  await tester.pump();
  expect(fokus.hasFocus, isTrue);
}

void main() {
  testWidgets('kolom di bawah dialog digulir ke atas keyboard sesudah dialog mengecil', (tester) async {
    await _bukaDialog(tester, penjaga: true);
    expect(_kolomTerlihat(tester), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tombol di atas kolom mati bersama kolomnya saat menyimpan: kolomnya tidak menahan fokus', (tester) async {
    aturLayar(tester, 390, _tinggiLayar);
    final kolom = FocusNode();
    final tombol = FocusNode();
    addTearDown(kolom.dispose);
    addTearDown(tombol.dispose);
    var sibuk = false;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => PenjagaKeyboard(child: child!),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => Column(
              children: [
                TextButton(focusNode: tombol, onPressed: sibuk ? null : () => setState(() => sibuk = true), child: const Text('Simpan')),
                TextField(focusNode: kolom, enabled: !sibuk),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Judul baru');
    tombol.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(sibuk, isTrue);
    expect(kolom.hasFocus, isFalse, reason: 'kolom mati yang memegang fokus tidak bisa disunting lagi di web');
    expect(find.text('Judul baru'), findsOneWidget);
  });

  group('mode pembaca layar: kolom yang tergulir keluar layar melepas fokusnya (A-200)', () {
    // Di web, simpul aksesibilitas kolom yang keluar layar dibuang bersama kotak isiannya. Bila kolomnya masih terfokus saat kembali,
    // kotak barunya kosong dan Flutter menerima isian kosong itu. Itu hanya terjadi di browser; yang diuji di sini fokusnya.
    late ScrollController gulir;
    late TextEditingController isi;
    late FocusNode fokus;

    setUp(() {
      gulir = ScrollController();
      isi = TextEditingController();
      fokus = FocusNode();
      addTearDown(gulir.dispose);
      addTearDown(isi.dispose);
      addTearDown(fokus.dispose);
    });

    for (final malas in [false, true]) {
      for (final (nama, ke) in [('sekali lompat', 2000.0), ('tepat sesudah seluruh kolomnya keluar', 710.0)]) {
        testWidgets('${malas ? 'ListView' : 'SingleChildScrollView'}, $nama: fokus lepas, isiannya tetap', (tester) async {
          await _pasangPanjang(tester, gulir: gulir, isi: isi, fokus: fokus, malas: malas);
          gulir.jumpTo(ke);
          await tester.pump();
          expect(fokus.hasFocus, isFalse);
          expect(tester.testTextInput.hasAnyClients, isFalse, reason: 'browser tidak boleh lagi mengirim isian untuk kolom ini');
          expect(isi.text, 'Isian yang baru diketik');
          gulir.jumpTo(0);
          await tester.pumpAndSettle();
          expect(find.text('Isian yang baru diketik'), findsOneWidget);
        });
      }
    }

    testWidgets('kolom yang masih terlihat sebagian tetap terfokus', (tester) async {
      await _pasangPanjang(tester, gulir: gulir, isi: isi, fokus: fokus);
      gulir.jumpTo(640);
      await tester.pump();
      expect(fokus.hasFocus, isTrue);
    });

    testWidgets('digulir menuju kolom yang difokus di luar layar: fokusnya tidak dilepas', (tester) async {
      await _pasangPanjang(tester, gulir: gulir, isi: isi, fokus: fokus);
      gulir.jumpTo(2500);
      await tester.pump();
      fokus.requestFocus();
      gulir.animateTo(500, duration: const Duration(milliseconds: 300), curve: Curves.linear);
      await tester.pumpAndSettle();
      expect(fokus.hasFocus, isTrue);
    });

    testWidgets('teks di dalam kolom yang bergulir sendiri tidak melepas fokus', (tester) async {
      await _pasangPanjang(tester, gulir: gulir, isi: isi, fokus: fokus);
      await tester.enterText(find.byType(TextField), [for (var i = 0; i < 40; i++) 'baris $i'].join('\n'));
      await tester.pumpAndSettle();
      final dalam = tester.state<ScrollableState>(find.descendant(of: find.byType(TextField), matching: find.byType(Scrollable)));
      dalam.position.jumpTo(dalam.position.maxScrollExtent);
      await tester.pump();
      dalam.position.jumpTo(0);
      await tester.pump();
      expect(fokus.hasFocus, isTrue);
    });

    testWidgets('tanpa pembaca layar: fokusnya tetap, seperti sebelumnya', (tester) async {
      await _pasangPanjang(tester, gulir: gulir, isi: isi, fokus: fokus);
      gulir.jumpTo(2000);
      await tester.pump();
      expect(fokus.hasFocus, isTrue);
    }, semanticsEnabled: false);
  });

  testWidgets('tanpa kolom yang difokus: tidak ada yang digulir dan tidak ada galat', (tester) async {
    aturLayar(tester, 390, _tinggiLayar);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpWidget(MaterialApp(builder: (context, child) => PenjagaKeyboard(child: child!), home: const Scaffold(body: Text('Halo'))));
    tester.view.viewInsets = const FakeViewPadding(bottom: _keyboard);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
