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
import 'package:portal/widget/merek.dart';

import '../bimbel/bersama/bantu_bersama.dart' show aturLayar, skalaTeks, ukuranLayar;

// Kerangka panel admin: enam menu (Program, Tryout, Bank soal, Pengguna, Alumni, Kabar), bilah bawah di bawah 900 dp dan rel di
// atasnya. Bilah bawah ponsel (di bawah 480 dp) memuat empat menu pertama dan Lainnya, yang membuka lembar bawah berisi Alumni
// dan Kabar, supaya label tetap satu baris. Font portal asli dimuat supaya lebar label terukur seperti di peramban (font bawaan
// tes selebar 1 em per huruf).

const List<String> _menu = ['Program', 'Tryout', 'Bank soal', 'Pengguna', 'Lainnya'];
const List<String> _menuLainnya = ['Alumni', 'Kabar'];
const List<String> _menuPenuh = ['Program', 'Tryout', 'Bank soal', 'Pengguna', 'Alumni', 'Kabar'];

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
          for (final r in [Rute.adminProgram, _ruteEditorProgram, Rute.adminUjian, Rute.adminBankSoal, Rute.adminPengguna, Rute.adminAlumni, Rute.adminKabar, _ruteLain])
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

/// Rute admin di luar keenam menu (tidak ada di portal saat ini): tidak boleh menyorot menu mana pun.
const String _ruteLain = '/admin/lain';

/// Editor satu program.
const String _ruteEditorProgram = '${Rute.adminProgram}/p1';

Finder _label(String teks) => find.descendant(of: find.byType(NavigationBar), matching: find.text(teks));

Finder _diLembar(String teks) => find.descendant(of: find.byType(BottomSheet), matching: find.text(teks));

List<String?> _labelBilah(WidgetTester tester) => [for (final d in tester.widgetList<NavigationDestination>(find.byType(NavigationDestination))) d.label];

int _terpilihBilah(WidgetTester tester) => tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;

Future<void> _ketuk(WidgetTester tester, Finder f) async {
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(_muatFont);

  testWidgets('bilah bawah ponsel: empat menu lalu Lainnya; /admin/alumni menyorot Lainnya', (tester) async {
    await _pasang(tester);
    expect(_labelBilah(tester), _menu);
    expect(_terpilihBilah(tester), 4);
    expect(find.text('isi ${Rute.adminAlumni}'), findsOneWidget);
    expect(find.text('Alumni'), findsNothing);
    expect(find.text('Kabar'), findsNothing);
  });

  testWidgets('Lainnya membuka lembar berisi Alumni dan Kabar; ketuk Kabar membuka /admin/kabar dan Lainnya tetap tersorot', (tester) async {
    final router = await _pasang(tester, lokasi: Rute.adminProgram);
    expect(_terpilihBilah(tester), 0);
    await _ketuk(tester, _label('Lainnya'));
    expect(find.byType(BottomSheet), findsOneWidget);
    for (final teks in _menuLainnya) {
      expect(_diLembar(teks), findsOneWidget, reason: teks);
    }
    expect(_terpilihBilah(tester), 0, reason: 'membuka lembar tidak mengubah halaman');
    await _ketuk(tester, _diLembar('Kabar'));
    expect(find.byType(BottomSheet), findsNothing);
    expect(router.routerDelegate.currentConfiguration.uri.path, Rute.adminKabar);
    expect(find.text('isi ${Rute.adminKabar}'), findsOneWidget);
    expect(_terpilihBilah(tester), 4);
    // Lembar menandai halaman yang sedang terbuka.
    await _ketuk(tester, _label('Lainnya'));
    expect(tester.widget<ListTile>(find.ancestor(of: _diLembar('Kabar'), matching: find.byType(ListTile))).selected, isTrue);
    expect(tester.widget<ListTile>(find.ancestor(of: _diLembar('Alumni'), matching: find.byType(ListTile))).selected, isFalse);
    await _ketuk(tester, _diLembar('Alumni'));
    expect(router.routerDelegate.currentConfiguration.uri.path, Rute.adminAlumni);
    expect(_terpilihBilah(tester), 4);
    await _ketuk(tester, _label('Program'));
    expect(router.routerDelegate.currentConfiguration.uri.path, Rute.adminProgram);
    expect(_terpilihBilah(tester), 0);
  });

  testWidgets('halaman di luar menu: rel dan bilah bawah tidak menyorot apa pun', (tester) async {
    await _pasang(tester, lokasi: _ruteLain, lebar: 1280, tinggi: 800);
    expect(tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex, isNull);
    await _pasang(tester, lokasi: _ruteLain);
    // NavigationBar selalu memilih satu indeks; item itu harus tergambar sama dengan item lain yang tidak terpilih.
    TextStyle? gaya(String teks) => tester.renderObject<RenderParagraph>(_label(teks)).text.style;
    expect(gaya('Program')?.fontWeight, gaya('Tryout')?.fontWeight);
    expect(gaya('Program')?.color, gaya('Tryout')?.color);
    final indikator = NavigationBarTheme.of(tester.element(find.byType(NavigationBar))).indicatorColor;
    expect(indikator, Colors.transparent);
  });

  testWidgets('rel di layar lebar memuat keenam menu', (tester) async {
    await _pasang(tester, lebar: 1280, tinggi: 800);
    final rel = tester.widget<NavigationRail>(find.byType(NavigationRail));
    expect([for (final d in rel.destinations) (d.label as Text).data], _menuPenuh);
    expect(rel.selectedIndex, 4);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('layar lebar: bilah merek 56 dp di atas rel; merek bertulisan dan label Admin; ketuk ke /admin/program', (tester) async {
    final router = await _pasang(tester, lebar: 1280, tinggi: 800, lokasi: Rute.adminKabar);
    final bilah = tester.getRect(find.byType(BilahMerekAdmin));
    expect(bilah, const Rect.fromLTWH(0, 0, 1280, 56));
    expect(tester.getRect(find.byType(NavigationRail)).top, greaterThanOrEqualTo(bilah.bottom));
    expect(tester.widget<NavigationRail>(find.byType(NavigationRail)).leading, isNull);
    expect(find.descendant(of: find.byType(BilahMerekAdmin), matching: find.text('Kertas Kosong')), findsOneWidget);
    expect(find.descendant(of: find.byType(BilahMerekAdmin), matching: find.text('Admin')), findsOneWidget);
    expect(find.byTooltip('Ke beranda'), findsOneWidget);
    await _ketuk(tester, find.byType(MerekTautan));
    expect(router.routerDelegate.currentConfiguration.uri.path, Rute.adminProgram);
    expect(tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex, 0);
  });

  testWidgets('layar lebar, skala teks 2: merek tinggal tanda kertas dan tetap bisa diketuk', (tester) async {
    final router = await _pasang(tester, lebar: 1280, tinggi: 800, skala: 2, lokasi: Rute.adminKabar);
    expect(tester.takeException(), isNull);
    expect(find.text('Kertas Kosong'), findsNothing);
    expect(find.text('Admin'), findsOneWidget);
    expect(tester.getSize(find.byType(BilahMerekAdmin)).height, 56);
    await _ketuk(tester, find.byType(MerekTautan));
    expect(router.routerDelegate.currentConfiguration.uri.path, Rute.adminProgram);
  });

  testWidgets('ponsel tidak berubah: tanpa bilah merek', (tester) async {
    await _pasang(tester);
    expect(find.byType(BilahMerekAdmin), findsNothing);
    expect(find.byType(MerekTautan), findsNothing);
  });

  // Editor program punya tombol Kembali sendiri, dan ruang isian di ponsel lebih berguna daripada menu bawah.
  testWidgets('editor program: menu bawah tidak tampil di ponsel tegak dan mendatar, tetapi tetap di tablet; halaman lain tidak berubah (A-211)', (tester) async {
    final bilah = find.byType(NavigationBar);
    for (final (lebar, tinggi, tampil) in const [(390.0, 844.0, false), (599.0, 900.0, false), (600.0, 900.0, true), (844.0, 479.0, false), (844.0, 480.0, true), (768.0, 1024.0, true)]) {
      await _pasang(tester, lokasi: _ruteEditorProgram, lebar: lebar, tinggi: tinggi);
      expect(bilah, tampil ? findsOneWidget : findsNothing, reason: '$lebar x $tinggi');
      expect(find.text('isi $_ruteEditorProgram'), findsOneWidget);
    }
    // Susunan layar lebar: rel tetap ada, dan bilah merek menyingkir hanya di layar pendek.
    for (final (lebar, tinggi, tampil) in const [(1280.0, 800.0, true), (932.0, 430.0, false)]) {
      await _pasang(tester, lokasi: _ruteEditorProgram, lebar: lebar, tinggi: tinggi);
      expect(tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex, 0);
      expect(find.byType(BilahMerekAdmin), tampil ? findsOneWidget : findsNothing, reason: '$lebar x $tinggi');
    }
    for (final lokasi in [Rute.adminProgram, Rute.adminKabar]) {
      for (final (lebar, tinggi) in const [(390.0, 844.0), (844.0, 390.0)]) {
        await _pasang(tester, lokasi: lokasi, lebar: lebar, tinggi: tinggi);
        expect(bilah, findsOneWidget, reason: '$lokasi, $lebar x $tinggi');
      }
      await _pasang(tester, lokasi: lokasi, lebar: 932, tinggi: 430);
      expect(find.byType(BilahMerekAdmin), findsOneWidget, reason: lokasi);
    }
  });

  testWidgets('rel: ketuk Kabar membuka /admin/kabar dan menyorotnya', (tester) async {
    final router = await _pasang(tester, lebar: 1280, tinggi: 800);
    await tester.tap(find.descendant(of: find.byType(NavigationRail), matching: find.text('Kabar')));
    await tester.pumpAndSettle();
    expect(router.routerDelegate.currentConfiguration.uri.path, Rute.adminKabar);
    expect(tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex, 5);
  });

  testWidgets('bilah bawah tablet (768 dp) memuat keenam menu tanpa Lainnya; ponsel (390 dp) empat dan Lainnya', (tester) async {
    await _pasang(tester, lebar: 768, tinggi: 1024, lokasi: Rute.adminKabar);
    expect(_labelBilah(tester), _menuPenuh);
    expect(_terpilihBilah(tester), 5);
    await _pasang(tester, lebar: 479, lokasi: Rute.adminKabar);
    expect(_labelBilah(tester), _menu);
    expect(_terpilihBilah(tester), 4);
    await _pasang(tester, lebar: 480, lokasi: Rute.adminKabar);
    expect(_labelBilah(tester), _menuPenuh);
  });

  for (final skala in skalaTeks) {
    testWidgets('390 dp, skala teks $skala: tiap label satu baris dan item minimal 48 dp, di bilah dan di lembar Lainnya', (tester) async {
      await _pasang(tester, skala: skala);
      void satuBaris(Finder f, String teks) {
        final p = tester.renderObject<RenderParagraph>(f);
        // Lebar alami label (tanpa dibungkus) tidak melebihi lebar yang tersedia: satu baris.
        expect(p.getMaxIntrinsicWidth(double.infinity), lessThanOrEqualTo(p.size.width + 0.5), reason: '"$teks" terbungkus');
      }

      for (final teks in _menu) {
        satuBaris(_label(teks), teks);
      }
      for (var i = 0; i < _menu.length; i++) {
        final ukuran = tester.getSize(find.byType(NavigationDestination).at(i));
        expect(ukuran.width, greaterThanOrEqualTo(48));
        expect(ukuran.height, greaterThanOrEqualTo(48));
      }
      await _ketuk(tester, _label('Lainnya'));
      for (final teks in _menuLainnya) {
        satuBaris(_diLembar(teks), teks);
        final ukuran = tester.getSize(find.ancestor(of: _diLembar(teks), matching: find.byType(ListTile)));
        expect(ukuran.height, greaterThanOrEqualTo(48), reason: teks);
      }
    });
  }

  for (final skala in [1.0, 1.15, 1.3, 1.5, 2.0]) {
    testWidgets('label bilah bawah satu baris dan ikonnya sejajar di ponsel sempit dan tablet, skala teks $skala (A-205)', (tester) async {
      for (final lebar in [320.0, 360.0, 390.0, AdminShell.lebarEnamMenu, 600.0]) {
        for (final lokasi in [Rute.adminProgram, Rute.adminPengguna]) {
          await _pasang(tester, lokasi: lokasi, lebar: lebar, skala: skala);
          final menu = lebar < AdminShell.lebarEnamMenu ? _menu : _menuPenuh;
          for (final teks in menu) {
            final baris = tester.renderObject<RenderParagraph>(_label(teks)).getBoxesForSelection(TextSelection(baseOffset: 0, extentOffset: teks.length));
            expect(baris, hasLength(1), reason: '"$teks" di $lokasi, lebar $lebar');
          }
          final ikon = find.descendant(of: find.byType(NavigationBar), matching: find.byType(Icon));
          expect({for (var i = 0; i < menu.length; i++) tester.getCenter(ikon.at(i)).dy}, hasLength(1), reason: '$lokasi, lebar $lebar');
        }
      }
    });
  }

  for (final (lebar, tinggi) in ukuranLayar) {
    for (final skala in skalaTeks) {
      testWidgets('tanpa overflow pada $lebar x $tinggi, skala teks $skala, termasuk lembar Lainnya', (tester) async {
        await _pasang(tester, lebar: lebar, tinggi: tinggi, skala: skala);
        expect(tester.takeException(), isNull);
        final ponsel = lebar < AdminShell.lebarEnamMenu;
        for (final teks in ponsel ? _menu : _menuPenuh) {
          expect(find.text(teks), findsOneWidget, reason: teks);
        }
        if (ponsel) {
          await _ketuk(tester, _label('Lainnya'));
          expect(tester.takeException(), isNull);
          for (final teks in _menuLainnya) {
            expect(_diLembar(teks), findsOneWidget, reason: teks);
            // Bisa dijangkau: di dalam layar.
            expect(tester.getRect(_diLembar(teks)).bottom, lessThanOrEqualTo(tinggi), reason: teks);
          }
        }
      });
    }
  }
}
