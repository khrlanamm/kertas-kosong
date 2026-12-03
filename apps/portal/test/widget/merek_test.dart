import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/widget/merek.dart';

Widget _bungkus(Widget anak) => MaterialApp(home: Scaffold(body: Center(child: anak)));

void main() {
  testWidgets('menampilkan tanda kertas dan nama dua baris', (tester) async {
    await tester.pumpWidget(_bungkus(const MerekPortal()));

    expect(find.text('KOMUNITAS'), findsOneWidget);
    expect(find.text('Kertas Kosong'), findsOneWidget);
    final gambar = tester.widget<Image>(find.byType(Image));
    expect((gambar.image as AssetImage).assetName, 'assets/kertas.png');
    expect(gambar.height, 40);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dibaca pembaca layar sebagai satu gambar berlabel', (tester) async {
    final semantik = tester.ensureSemantics();
    await tester.pumpWidget(_bungkus(const MerekPortal()));

    expect(find.bySemanticsLabel('Komunitas Kertas Kosong'), findsOneWidget);
    expect(
      tester.getSemantics(find.byType(MerekPortal)),
      matchesSemantics(label: 'Komunitas Kertas Kosong', isImage: true),
    );
    // Teks nama tidak dibacakan terpisah.
    expect(find.bySemanticsLabel('Kertas Kosong'), findsNothing);
    semantik.dispose();
  });

  testWidgets('tampilTeks: false hanya menampilkan tanda', (tester) async {
    final semantik = tester.ensureSemantics();
    await tester.pumpWidget(_bungkus(const MerekPortal(ukuran: 56, tampilTeks: false)));

    expect(find.text('KOMUNITAS'), findsNothing);
    expect(find.text('Kertas Kosong'), findsNothing);
    expect(tester.widget<Image>(find.byType(Image)).height, 56);
    expect(find.bySemanticsLabel('Komunitas Kertas Kosong'), findsOneWidget);
    semantik.dispose();
  });

  testWidgets('terang: nama berwarna putih untuk latar gelap', (tester) async {
    await tester.pumpWidget(_bungkus(const MerekPortal(terang: true)));

    expect(tester.widget<Text>(find.text('Kertas Kosong')).style?.color, Colors.white);
  });

  testWidgets('teks besar tidak membuat baris meluap di layar sempit', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: Scaffold(
            body: Center(child: SizedBox(width: 240, child: Row(children: const [Flexible(child: MerekPortal(ukuran: 56))]))),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
  });
}
