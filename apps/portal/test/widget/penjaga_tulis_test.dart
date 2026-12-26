import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/layanan/batas_tulis.dart';
import 'package:portal/tema.dart';
import 'package:portal/util/tahan_tutup.dart';
import 'package:portal/widget/penjaga_tulis.dart';

import '../bimbel/bantu/bantu_portal.dart';

const String _ditolak = 'Perubahan yang tadi tertunda ditolak server. Buka lagi, periksa, lalu simpan ulang.';
const String _tersimpan = 'Perubahan yang tadi tertunda sudah tersimpan.';

/// [jumlah] tulisan yang sudah lewat batas waktunya; masing-masing dijawab lewat completer-nya.
Future<List<Completer<void>>> _tertunda(WidgetTester tester, int jumlah) async {
  final server = [for (var i = 0; i < jumlah; i++) Completer<void>()];
  for (final s in server) {
    unawaited(batasiTulis(s.future).then<void>((_) {}, onError: (Object _) {}));
  }
  await tester.pump(batasTulis);
  expect(tulisanTertunda.value, jumlah);
  return server;
}

Finder get _tutup => find.descendant(of: find.byType(SnackBar), matching: find.byIcon(Icons.close));

void main() {
  group('PenjagaTulis', () {
    Future<void> pasang(WidgetTester tester) => tester.pumpWidget(
      MaterialApp(
        theme: buatTema(),
        builder: (context, child) => PenjagaTulis(child: child!),
        home: const Scaffold(body: Text('halaman')),
      ),
    );

    testWidgets('dua tulisan tertunda, satu ditolak: satu pesan gagal sesudah keduanya dijawab, menetap sampai ditutup', (tester) async {
      await pasang(tester);
      final server = await _tertunda(tester, 2);
      server.first.completeError(StateError('ditolak'));
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing, reason: 'masih ada yang ditunggu');
      server.last.complete();
      await tester.pumpAndSettle();
      expect(find.text(_ditolak), findsOneWidget);
      expect(find.text(_tersimpan), findsNothing);

      await tester.pump(const Duration(minutes: 5));
      await tester.pumpAndSettle();
      expect(find.text(_ditolak), findsOneWidget);
      await tester.tap(_tutup);
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('jawaban datang bersamaan, yang ditolak lebih dulu: pesan berhasil tidak menimpa pesan gagal', (tester) async {
      await pasang(tester);
      final server = await _tertunda(tester, 2);
      server.first.completeError(StateError('ditolak'));
      server.last.complete();
      await tester.pumpAndSettle();
      expect(find.text(_ditolak), findsOneWidget);
      expect(find.text(_tersimpan), findsNothing);
    });

    testWidgets('semuanya tersimpan: satu pesan singkat, juga sesudah kegagalan sebelumnya', (tester) async {
      await pasang(tester);
      (await _tertunda(tester, 1)).single.completeError(StateError('ditolak'));
      await tester.pumpAndSettle();
      expect(find.text(_ditolak), findsOneWidget);

      for (final s in await _tertunda(tester, 2)) {
        s.complete();
      }
      await tester.pumpAndSettle();
      expect(find.text(_tersimpan), findsOneWidget);
      expect(find.text(_ditolak), findsNothing);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('formulir yang masih terbuka mengabarkan hasilnya sendiri; penolakan yang lain tetap dikabarkan di sini (A-227)', (tester) async {
      await pasang(tester);
      Future<Completer<void>> formulir() async {
        final server = Completer<void>();
        unawaited(tungguTulis(() => batasiTulis(server.future), tertunda: () {}, disampaikan: () => true).then<void>((_) {}, onError: (Object _) {}));
        await tester.pump(batasTulis);
        return server;
      }

      for (final gagal in [false, true]) {
        final server = await formulir();
        gagal ? server.completeError(StateError('ditolak')) : server.complete();
        await tester.pumpAndSettle();
        expect(tulisanTertunda.value, 0);
        expect(find.byType(SnackBar), findsNothing);
      }

      final lain = (await _tertunda(tester, 1)).single;
      final milikFormulir = await formulir();
      lain.completeError(StateError('ditolak'));
      await tester.pumpAndSettle();
      milikFormulir.complete();
      await tester.pumpAndSettle();
      expect(find.text(_ditolak), findsOneWidget);
    });

    testWidgets('jawaban tryout yang ditolak punya kalimat sendiri, juga bila ada perubahan lain yang ikut ditolak (A-227)', (tester) async {
      const jawaban = 'Jawaban tryout yang terakhir tidak sempat terkirim karena koneksi terputus.';
      await pasang(tester);
      final kiriman = Completer<void>();
      titipTulisan(kiriman.future, babak: babakTulis);
      kiriman.completeError(StateError('ditolak'));
      await tester.pumpAndSettle();
      expect(find.text(jawaban), findsOneWidget);

      final lain = (await _tertunda(tester, 1)).single;
      final kedua = Completer<void>();
      titipTulisan(kedua.future, babak: babakTulis);
      lain.completeError(StateError('ditolak'));
      kedua.completeError(StateError('ditolak'));
      await tester.pumpAndSettle();
      expect(find.text('$jawaban $_ditolak'), findsOneWidget);
    });

    testWidgets('browser bertanya sebelum tab ditutup selama masih ada tulisan yang tertunda', (tester) async {
      final pertanyaan = <bool>[];
      final asli = aturPertanyaanPeramban;
      aturPertanyaanPeramban = pertanyaan.add;
      addTearDown(() => aturPertanyaanPeramban = asli);
      await pasang(tester);
      expect(pertanyaan, isEmpty);
      final server = await _tertunda(tester, 2);
      expect(pertanyaan, [true]);
      server.first.complete();
      await tester.pumpAndSettle();
      expect(pertanyaan, [true], reason: 'masih ada yang ditunggu');
      server.last.complete();
      await tester.pumpAndSettle();
      expect(pertanyaan, [true, false]);
    });

    testWidgets('tulisan yang dijawab tepat waktu tidak menampilkan apa pun', (tester) async {
      await pasang(tester);
      final server = Completer<void>();
      unawaited(batasiTulis(server.future));
      await tester.pump(const Duration(seconds: 5));
      server.complete();
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);
    });
  });

  testWidgets('terpasang di portal: penolakan yang terlambat terlihat di halaman mana pun', (tester) async {
    final router = await pasangPortal(tester, [
      for (final r in ['/satu', '/dua']) GoRoute(path: r, builder: (_, _) => Scaffold(body: Text('halaman $r'))),
    ]);
    final server = (await _tertunda(tester, 1)).single;
    router.go('/dua');
    await tester.pumpAndSettle();
    server.completeError(StateError('ditolak'));
    await tester.pumpAndSettle();
    expect(find.text('halaman /dua'), findsOneWidget);
    expect(find.text(_ditolak), findsOneWidget);
  });
}
