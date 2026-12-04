import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/halaman/admin/admin_shell.dart';
import 'package:portal/rute_bimbel/rute_path.dart';
import 'package:portal/tema.dart';

import '../bimbel/bersama/bantu_bersama.dart' show aturLayar, skalaTeks, ukuranLayar;

// Kerangka panel admin: enam menu (Program, Tryout, Bank soal, Pengguna, Alumni, Kabar), bilah bawah di bawah 900 dp dan rel di
// atasnya. Bilah bawah ponsel (di bawah 480 dp) hanya memuat lima menu pertama supaya label tetap satu baris.
// Font portal asli dimuat supaya lebar label terukur seperti di peramban (font bawaan tes selebar 1 em per huruf).

const List<String> _menu = ['Program', 'Tryout', 'Bank soal', 'Pengguna', 'Alumni'];
const List<String> _menuPenuh = [..._menu, 'Kabar'];

Future<void> _muatFont() async {
  final pemuat = FontLoader(keluargaFont);
  for (final berkas in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    pemuat.addFont(File('assets/fonts/PlusJakartaSans-$berkas.ttf').readAsBytes().then(ByteData.sublistView));
  }
  await pemuat.load();
}

Future<GoRouter> _pasang(WidgetTester tester, {String lokasi = Rute.adminAlumni, double lebar = 390, double tinggi = 844, double skala = 1.0}) async {
  aturLayar(tester, lebar, tinggi);
  final router = GoRouter(
    initialLocation: lokasi,
    routes: [
      ShellRoute(
        builder: (context, state, child) => AdminShell(lokasi: state.matchedLocation, child: child),
        routes: [
          for (final r in [Rute.adminProgram, Rute.adminUjian, Rute.adminBankSoal, Rute.adminPengguna, Rute.adminAlumni, Rute.adminKabar])
            GoRoute(path: r, builder: (context, state) => Center(child: Text('isi $r'))),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    MaterialApp.router(
      theme: buatTema(),
      routerConfig: router,
      builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(skala)), child: child!),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

Finder _label(String teks) => find.descendant(of: find.byType(NavigationBar), matching: find.text(teks));

void main() {
  setUpAll(_muatFont);

  testWidgets('bilah bawah: lima menu berurutan dengan Alumni terakhir dan terpilih di /admin/alumni', (tester) async {
    await _pasang(tester);
    expect([for (final d in tester.widgetList<NavigationDestination>(find.byType(NavigationDestination))) d.label], _menu);
    expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 4);
    expect(find.text('isi ${Rute.adminAlumni}'), findsOneWidget);
  });

  testWidgets('ketuk Alumni membuka /admin/alumni; ketuk Program kembali', (tester) async {
    final router = await _pasang(tester, lokasi: Rute.adminProgram);
    expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 0);
    await tester.tap(_label('Alumni'));
    await tester.pumpAndSettle();
    expect(router.routerDelegate.currentConfiguration.uri.path, Rute.adminAlumni);
    expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 4);
    await tester.tap(_label('Program'));
    await tester.pumpAndSettle();
    expect(router.routerDelegate.currentConfiguration.uri.path, Rute.adminProgram);
  });

  testWidgets('rel di layar lebar memuat keenam menu', (tester) async {
    await _pasang(tester, lebar: 1280, tinggi: 800);
    final rel = tester.widget<NavigationRail>(find.byType(NavigationRail));
    expect([for (final d in rel.destinations) (d.label as Text).data], _menuPenuh);
    expect(rel.selectedIndex, 4);
  });

  testWidgets('rel: ketuk Kabar membuka /admin/kabar dan menyorotnya', (tester) async {
    final router = await _pasang(tester, lebar: 1280, tinggi: 800);
    await tester.tap(find.descendant(of: find.byType(NavigationRail), matching: find.text('Kabar')));
    await tester.pumpAndSettle();
    expect(router.routerDelegate.currentConfiguration.uri.path, Rute.adminKabar);
    expect(tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex, 5);
  });

  testWidgets('bilah bawah tablet (768 dp) memuat keenam menu; ponsel (390 dp) lima', (tester) async {
    await _pasang(tester, lebar: 768, tinggi: 1024, lokasi: Rute.adminKabar);
    expect([for (final d in tester.widgetList<NavigationDestination>(find.byType(NavigationDestination))) d.label], _menuPenuh);
    expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 5);
    await _pasang(tester);
    expect([for (final d in tester.widgetList<NavigationDestination>(find.byType(NavigationDestination))) d.label], _menu);
  });

  for (final skala in skalaTeks) {
    testWidgets('390 dp, skala teks $skala: tiap label muat satu baris dan item minimal 48 dp', (tester) async {
      await _pasang(tester, skala: skala);
      for (final teks in _menu) {
        final p = tester.renderObject<RenderParagraph>(_label(teks));
        // Lebar alami label (tanpa dibungkus) tidak melebihi lebar yang tersedia: satu baris.
        expect(p.getMaxIntrinsicWidth(double.infinity), lessThanOrEqualTo(p.size.width + 0.5), reason: '"$teks" terbungkus');
      }
      for (var i = 0; i < _menu.length; i++) {
        final ukuran = tester.getSize(find.byType(NavigationDestination).at(i));
        expect(ukuran.width, greaterThanOrEqualTo(48));
        expect(ukuran.height, greaterThanOrEqualTo(48));
      }
    });
  }

  for (final (lebar, tinggi) in ukuranLayar) {
    for (final skala in skalaTeks) {
      testWidgets('tanpa overflow pada $lebar x $tinggi, skala teks $skala', (tester) async {
        await _pasang(tester, lebar: lebar, tinggi: tinggi, skala: skala);
        expect(tester.takeException(), isNull);
        for (final teks in _menu) {
          expect(find.text(teks), findsOneWidget, reason: teks);
        }
      });
    }
  }
}
