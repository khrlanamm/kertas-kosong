import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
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

  group('MerekTautan', () {
    Future<GoRouter> pasang(WidgetTester tester, Widget merek) async {
      final router = GoRouter(
        initialLocation: '/lain',
        routes: [
          GoRoute(path: '/lain', builder: (context, state) => Scaffold(body: Center(child: merek))),
          GoRoute(path: '/beranda', builder: (context, state) => const Scaffold(body: Text('isi beranda'))),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      return router;
    }

    testWidgets('ketuk merek membuka tujuan', (tester) async {
      final router = await pasang(tester, const MerekTautan(tujuan: '/beranda'));
      expect(find.text('Kertas Kosong'), findsOneWidget);
      await tester.tap(find.byType(MerekTautan));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/beranda');
      expect(find.text('isi beranda'), findsOneWidget);
    });

    testWidgets('dibaca sebagai satu tautan ke beranda dengan tooltip', (tester) async {
      final semantik = tester.ensureSemantics();
      await pasang(tester, const MerekTautan(tujuan: '/beranda'));
      expect(
        tester.getSemantics(find.byType(MerekTautan)),
        matchesSemantics(label: 'Komunitas Kertas Kosong, ke beranda', isLink: true, isFocusable: true, hasTapAction: true, hasFocusAction: true),
      );
      expect(find.byTooltip('Ke beranda'), findsOneWidget);
      semantik.dispose();
    });

    testWidgets('sasaran sentuh minimal 48 dp, juga saat ringkas', (tester) async {
      await pasang(tester, const MerekTautan(tujuan: '/beranda', ukuran: 20, ringkas: true));
      expect(find.text('Kertas Kosong'), findsNothing);
      final ukuran = tester.getSize(find.byType(InkWell));
      expect(ukuran.width, greaterThanOrEqualTo(48));
      expect(ukuran.height, greaterThanOrEqualTo(48));
    });

    testWidgets('padaKetuk dipakai sebagai pengganti tujuan', (tester) async {
      var diketuk = 0;
      await pasang(tester, MerekTautan(padaKetuk: () => diketuk++, keterangan: 'Buka situs', labelSemantik: 'Komunitas Kertas Kosong, buka situs'));
      await tester.tap(find.byType(MerekTautan));
      await tester.pump();
      expect(diketuk, 1);
      expect(find.byTooltip('Buka situs'), findsOneWidget);
    });

    testWidgets('lebarAlami sama dengan lebar yang digambar', (tester) async {
      late BuildContext konteks;
      await pasang(
        tester,
        Builder(
          builder: (context) {
            konteks = context;
            return const Row(mainAxisSize: MainAxisSize.min, children: [MerekTautan(tujuan: '/beranda')]);
          },
        ),
      );
      final lebar = tester.getSize(find.byType(MerekTautan)).width;
      expect(MerekTautan.lebarAlami(konteks), closeTo(lebar, 1.5));
      expect(MerekTautan.lebarAlami(konteks, ringkas: true), lessThan(lebar));
    });
  });
}
