import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/layanan/panggilan_lambat.dart';

import '../bimbel/bantu/bantu_portal.dart';

void main() {
  final kalimat = find.text('Server belum menjawab. Masih menunggu...');

  testWidgets('di portal: tampil di atas dialog, tidak menghalangi tombol di bawahnya, hilang begitu dijawab', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ditekan = <String>[];
    Widget tombolAtas(String nama, VoidCallback saatTekan) => Align(
      alignment: Alignment.topCenter,
      child: SizedBox(width: 390, height: 60, child: TextButton(onPressed: saatTekan, child: Text(nama))),
    );
    await pasangPortal(tester, [
      GoRoute(
        path: '/satu',
        builder: (context, _) => Scaffold(
          body: tombolAtas(
            'halaman',
            () {
              ditekan.add('halaman');
              unawaited(showDialog<void>(context: context, builder: (_) => Dialog.fullscreen(child: tombolAtas('dialog', () => ditekan.add('dialog')))));
            },
          ),
        ),
      ),
    ]);

    final server = Completer<void>();
    unawaited(pantauPanggilan(() => server.future));
    await tester.pump(const Duration(seconds: 14));
    expect(kalimat, findsNothing);
    await tester.pump(const Duration(seconds: 2));
    expect(kalimat, findsOneWidget);
    expect(find.semantics.byPredicate((n) => n.label == 'Server belum menjawab. Masih menunggu...' && n.flagsCollection.isLiveRegion), findsOne);

    final kotak = tester.getRect(kalimat);
    expect(kotak.center.dx, closeTo(195, 1));
    expect(kotak.bottom, lessThan(60), reason: 'di atas layar, menutupi tombol tes ini');
    await tester.tapAt(kotak.center);
    await tester.pumpAndSettle();
    expect(kalimat, findsOneWidget, reason: 'dialog tidak menutupinya');
    expect(find.ancestor(of: kalimat, matching: find.byType(Navigator)), findsNothing);
    await tester.tapAt(kotak.center);
    expect(ditekan, ['halaman', 'dialog']);

    server.complete();
    await tester.pump();
    await tester.pump();
    expect(kalimat, findsNothing);
  });

  testWidgets('layar 320 dengan teks besar: kalimatnya membungkus, tidak meluap', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pasangPortal(tester, [GoRoute(path: '/satu', builder: (_, _) => const Scaffold(body: Text('halaman')))]);
    final server = Completer<void>();
    unawaited(pantauPanggilan(() => server.future));
    await tester.pump(const Duration(seconds: 16));
    await tester.pump();
    expect(kalimat, findsOneWidget);
    final kotak = tester.getRect(kalimat);
    expect(kotak.left, greaterThanOrEqualTo(0));
    expect(kotak.right, lessThanOrEqualTo(320));
    expect(tester.takeException(), isNull);
    server.complete();
    await tester.pump();
  });
}
