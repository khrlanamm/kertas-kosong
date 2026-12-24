import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/util/tutup_popup.dart';

import '../bimbel/rute/bantu_rute.dart' show RiwayatPeramban;

// Back peramban saat dialog terbuka: dialog tidak boleh tertinggal di atas halaman lain dalam kerangka yang sama.

void main() {
  Future<GoRouter> pasang(WidgetTester tester) async {
    final router = GoRouter(
      initialLocation: '/a',
      routes: [
        ShellRoute(
          builder: (context, state, child) => Scaffold(body: child),
          routes: [
            for (final p in ['a', 'b'])
              GoRoute(
                path: '/$p',
                builder: (context, state) => TextButton(
                  onPressed: () => showDialog<void>(context: context, builder: (_) => const AlertDialog(title: Text('Dialog'))),
                  child: Text('Halaman $p'),
                ),
              ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    addTearDown(tutupPopupSaatPindah(router));
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    return router;
  }

  testWidgets('pindah halaman menutup dialog', (tester) async {
    final router = await pasang(tester);
    await tester.tap(find.text('Halaman a'));
    await tester.pumpAndSettle();
    expect(find.text('Dialog'), findsOneWidget);
    router.go('/b');
    await tester.pumpAndSettle();
    expect(find.text('Halaman b'), findsOneWidget);
    expect(find.text('Dialog'), findsNothing);
  });

  testWidgets('pindah halaman menutup halaman penuh yang dibuka tanpa alamat', (tester) async {
    final router = await pasang(tester);
    final konteks = tester.element(find.text('Halaman a'));
    unawaited(Navigator.of(konteks, rootNavigator: true).push<void>(MaterialPageRoute(builder: (_) => const Scaffold(body: Text('Kelola materi')))));
    await tester.pumpAndSettle();
    expect(find.text('Kelola materi'), findsOneWidget);
    router.go('/b');
    await tester.pumpAndSettle();
    expect(find.text('Kelola materi'), findsNothing);
    expect(find.text('Halaman b'), findsOneWidget);
  });

  testWidgets('Back dari halaman yang dibuka dengan push menutup dialognya', (tester) async {
    final riwayat = RiwayatPeramban(tester);
    final router = await pasang(tester);
    unawaited(router.push('/b'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Halaman b'));
    await tester.pumpAndSettle();
    expect(find.text('Dialog'), findsOneWidget);
    await riwayat.kembali(router);
    await tester.pumpAndSettle();
    expect(find.text('Halaman a'), findsOneWidget);
    expect(find.text('Dialog'), findsNothing);
  });

  testWidgets('perubahan query tidak menutup dialog', (tester) async {
    final router = await pasang(tester);
    await tester.tap(find.text('Halaman a'));
    await tester.pumpAndSettle();
    router.go('/a?tab=info');
    await tester.pumpAndSettle();
    expect(find.text('Dialog'), findsOneWidget);
  });
}
