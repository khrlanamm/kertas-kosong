import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/util/riwayat_browser.dart';

import '../bimbel/rute/bantu_rute.dart' show RiwayatPeramban;

void main() {
  group('jagaRiwayat', () {
    late RiwayatPeramban riwayat;

    /// Jawaban halaman yang ditinggalkan, seperti "Buang perubahan?". Null: tidak bertanya.
    Completer<bool>? jawaban;

    Future<GoRouter> pasang(WidgetTester tester) async {
      jawaban = null;
      riwayat = RiwayatPeramban(tester);
      final router = GoRouter(
        initialLocation: '/a',
        routes: [
          for (final p in ['/a', '/b', '/c'])
            GoRoute(path: p, onExit: (context, state) => jawaban?.future ?? true, builder: (context, state) => Scaffold(body: Text('halaman $p'))),
        ],
      );
      addTearDown(router.dispose);
      addTearDown(jagaRiwayat(router));
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      router.go('/b');
      await tester.pumpAndSettle();
      expect(riwayat.alamat, ['/a', '/b']);
      return router;
    }

    testWidgets('go() ke halaman yang sedang terbuka tidak menambah entri', (tester) async {
      final router = await pasang(tester);
      router.go('/b');
      await tester.pumpAndSettle();
      expect(riwayat.alamat, ['/a', '/b']);
    });

    testWidgets('go() yang ditahan tidak menambah entri, juga sesudah pertanyaannya lama terbuka; Kembali ke halaman sebelumnya', (tester) async {
      final router = await pasang(tester);
      for (var i = 0; i < 2; i++) {
        final tanya = jawaban = Completer<bool>();
        router.go('/c');
        await tester.pumpAndSettle();
        tanya.complete(false);
        await tester.pumpAndSettle();
        expect(find.text('halaman /b'), findsOneWidget);
      }
      jawaban = null;
      expect(riwayat.alamat, ['/a', '/b']);
      await riwayat.kembali(router);
      await tester.pumpAndSettle();
      expect(find.text('halaman /a'), findsOneWidget);
      expect(riwayat.alamat, ['/a']);
    });

    testWidgets('go() yang akhirnya dibolehkan menambah satu entri', (tester) async {
      final router = await pasang(tester);
      final tanya = jawaban = Completer<bool>();
      router.go('/c');
      await tester.pumpAndSettle();
      tanya.complete(true);
      await tester.pumpAndSettle();
      expect(find.text('halaman /c'), findsOneWidget);
      expect(riwayat.alamat, ['/a', '/b', '/c']);
    });

    testWidgets('dua go() ke halaman yang sama dalam satu frame: halaman sebelumnya tetap di riwayat', (tester) async {
      final router = await pasang(tester);
      router
        ..go('/c')
        ..go('/c');
      await tester.pumpAndSettle();
      expect(riwayat.alamat, ['/a', '/b', '/c']);
    });

    testWidgets('Kembali yang ditahan menulis lagi alamat halaman ini, sebab browser sudah pindah', (tester) async {
      final router = await pasang(tester);
      final tanya = jawaban = Completer<bool>();
      await riwayat.kembali(router);
      await tester.pumpAndSettle();
      expect(riwayat.alamat, ['/a']);
      tanya.complete(false);
      await tester.pumpAndSettle();
      expect(find.text('halaman /b'), findsOneWidget);
      expect(riwayat.alamat, ['/a', '/b']);
    });
  });
}
