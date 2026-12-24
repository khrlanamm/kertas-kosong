import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/tema.dart';
import 'package:portal/widget/umum.dart';

// Widget dan fungsi bersama di lib/widget/umum.dart yang dipakai hampir semua halaman.

void _aturLayar(WidgetTester tester, {double lebar = 390, double tinggi = 844}) {
  tester.view.physicalSize = Size(lebar, tinggi);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _pasang(WidgetTester tester, Widget isi, {double lebar = 390, double tinggi = 844, double skala = 1}) async {
  _aturLayar(tester, lebar: lebar, tinggi: tinggi);
  await tester.pumpWidget(
    MaterialApp(
      theme: buatTema(),
      builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(skala)), child: child!),
      home: Scaffold(body: isi),
    ),
  );
}

/// Kolom isian dan tombol "Simpan" yang bertanya lewat [konfirmasi] dulu, seperti editor kabar. [matikan]: kolomnya mati begitu
/// dijawab ya (sedang menyimpan).
class _FormulirBertanya extends StatefulWidget {
  const _FormulirBertanya({required this.fokusKolom, required this.fokusTombol, required this.matikan});

  final FocusNode fokusKolom;
  final FocusNode fokusTombol;
  final bool matikan;

  @override
  State<_FormulirBertanya> createState() => _FormulirBertanyaState();
}

class _FormulirBertanyaState extends State<_FormulirBertanya> {
  bool _sibuk = false;
  bool? jawaban;

  Future<void> _simpan() async {
    final ya = await konfirmasi(context, judul: 'Simpan perubahan?', isi: 'Kabar ini sudah terbit.', ya: 'Simpan');
    setState(() {
      jawaban = ya;
      _sibuk = ya && widget.matikan;
    });
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      TextField(focusNode: widget.fokusKolom, enabled: !_sibuk, decoration: const InputDecoration(labelText: 'Judul')),
      TextButton(focusNode: widget.fokusTombol, onPressed: _sibuk ? null : _simpan, child: const Text('Simpan kabar')),
    ],
  );
}

void main() {
  group('konfirmasi: fokus', () {
    late FocusNode kolom;
    late FocusNode tombol;
    setUp(() {
      kolom = FocusNode();
      tombol = FocusNode();
      addTearDown(kolom.dispose);
      addTearDown(tombol.dispose);
    });

    Future<_FormulirBertanyaState> buka(WidgetTester tester, {required bool dariKolom, bool matikan = false}) async {
      await _pasang(tester, _FormulirBertanya(fokusKolom: kolom, fokusTombol: tombol, matikan: matikan));
      if (dariKolom) {
        await tester.enterText(find.byType(TextField), 'Judul baru');
        await tester.pump();
        expect(kolom.hasPrimaryFocus, isTrue);
        // Ketukan pembaca layar datang tanpa peristiwa sentuh, jadi kolomnya tetap memegang fokus halaman.
        tester.semantics.tap(find.semantics.byLabel('Simpan kabar'));
      } else {
        tombol.requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      }
      await tester.pumpAndSettle();
      expect(find.text('Simpan perubahan?'), findsOneWidget);
      return tester.state<_FormulirBertanyaState>(find.byType(_FormulirBertanya));
    }

    bool terfokus(WidgetTester tester, String teksTombol) => Focus.of(tester.element(find.text(teksTombol))).hasPrimaryFocus;

    testWidgets('fokus awal di Batal: Enter yang tidak sengaja tidak menjalankan tindakannya', (tester) async {
      final s = await buka(tester, dariKolom: false);
      expect(terfokus(tester, 'Batal'), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(s.jawaban, isFalse);
      expect(tombol.hasPrimaryFocus, isTrue, reason: 'pemakai papan ketik kembali ke tombol yang tadi ditekan');
    });

    testWidgets('Tab lalu Enter menjawab ya', (tester) async {
      final s = await buka(tester, dariKolom: false);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(terfokus(tester, 'Simpan'), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(s.jawaban, isTrue);
    });

    testWidgets('Escape menutup dialog tanpa menjalankan tindakannya', (tester) async {
      final s = await buka(tester, dariKolom: false);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Simpan perubahan?'), findsNothing);
      expect(s.jawaban, isFalse);
    });

    testWidgets('dijawab ya: kolom yang tadi diketik tidak mendapat fokus lagi', (tester) async {
      final s = await buka(tester, dariKolom: true);
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(s.jawaban, isTrue);
      expect(kolom.hasFocus, isFalse);
    });

    testWidgets('dijawab ya lalu kolomnya dimatikan: tidak pernah sempat berfokus lagi, dan isinya tetap', (tester) async {
      final s = await buka(tester, dariKolom: true, matikan: true);
      var berfokus = false;
      kolom.addListener(() => berfokus = berfokus || kolom.hasFocus);
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(s.jawaban, isTrue);
      expect(berfokus, isFalse, reason: 'mesin teks web gagal menyunting kolom yang fokusnya dipulihkan tepat saat dimatikan');
      expect(tester.takeException(), isNull);
      expect(find.text('Judul baru'), findsOneWidget);
    });

    testWidgets('dijawab Batal: kolom yang tadi diketik mendapat fokusnya lagi', (tester) async {
      final s = await buka(tester, dariKolom: true);
      expect(kolom.hasFocus, isFalse, reason: 'keyboard ponsel tertutup selama dialog terbuka');
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(s.jawaban, isFalse);
      expect(kolom.hasPrimaryFocus, isTrue);
    });
  });
}
