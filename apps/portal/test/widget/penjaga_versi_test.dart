import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/layanan/batas_tulis.dart';
import 'package:portal/util/bimbel/jam_server.dart' show jamPerangkatProvider;
import 'package:portal/util/bimbel/suntingan_belum_disimpan.dart';
import 'package:portal/util/tahan_tutup.dart';
import 'package:portal/widget/penjaga_versi.dart';

import '../bimbel/bantu/bantu_portal.dart';

// Tab yang dibuka sebelum rilis: PenjagaVersi membandingkan versinya dengan versi.json dan hanya menawarkan memuat ulang.

const _versiKini = '2026-12-25-0900-aaaaaaa';
const _versiBaru = '2026-12-26-1000-bbbbbbb';
const _lokasi = [
  '/beranda',
  '/admin/program/p1',
  '/program/p1/daftar/peserta',
  '/ujian/u1/kerjakan/s1',
  '/absen',
  '/v',
  '/v/KODE',
  '/pertemuan/p1/t1/qr',
  '/admin/program/p1/qr',
];

/// Portal kecil dengan [PenjagaVersi] di atas semua halaman, jam yang digeser tes, dan server yang menyebut [terpasang].
class _Dunia {
  _Dunia(this.tester);

  final WidgetTester tester;
  DateTime jam = DateTime(2026, 12, 26, 11);
  String? terpasang = _versiBaru;
  int ditanya = 0;
  int dimuatUlang = 0;

  late final GoRouter router = GoRouter(
    initialLocation: _lokasi.first,
    routes: [for (final l in _lokasi) GoRoute(path: l, builder: (context, state) => Scaffold(body: Text('halaman $l')))],
  );

  Future<void> pasang({String versiKini = _versiKini}) async {
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [jamPerangkatProvider.overrideWithValue(() => jam)],
        child: MaterialApp.router(
          routerConfig: router,
          builder: (context, child) => PenjagaVersi(
            router: router,
            versiKini: versiKini,
            ambil: () async {
              ditanya++;
              return terpasang;
            },
            muatUlang: () => dimuatUlang++,
            child: child!,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  PenandaSuntingan get penanda => ProviderScope.containerOf(tester.element(find.byType(PenjagaVersi))).read(suntinganBelumDisimpanProvider);

  /// Waktu berlalu, untuk jam perangkat dan pewaktu sekaligus.
  Future<void> maju(Duration lama) async {
    jam = jam.add(lama);
    await tester.pump(lama);
    await tester.pumpAndSettle();
  }

  Future<void> kembaliKeTab() async {
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
  }

  Future<void> buka(String lokasi) async {
    router.go(lokasi);
    await tester.pumpAndSettle();
  }

  Future<void> tekan(String label) async {
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
  }
}

void main() {
  final spanduk = find.text('Versi baru portal tersedia. Simpan dulu isianmu, lalu muat ulang.');

  testWidgets('versi yang terpasang berbeda: ditawarkan saat tab aktif lagi, dan hilang bila versinya kembali sama', (tester) async {
    final d = _Dunia(tester);
    await d.pasang();
    expect(d.ditanya, 0, reason: 'portal yang baru dibuka pasti versi terpasang');
    await d.kembaliKeTab();
    expect(d.ditanya, 1);
    expect(spanduk, findsOneWidget);
    expect(d.dimuatUlang, 0, reason: 'tidak pernah memuat ulang sendiri');

    // Rilis dibatalkan ke versi yang sedang dipakai tab ini.
    d.terpasang = _versiKini;
    await d.maju(const Duration(minutes: 15));
    await d.kembaliKeTab();
    expect(spanduk, findsNothing);
  });

  testWidgets('versi sama, versi yang tidak terbaca, dan build pengembangan: tidak ada spanduk', (tester) async {
    for (final (versiKini, terpasang, ditanya) in [(_versiBaru, _versiBaru, 1), (_versiKini, null, 1), ('dev', _versiBaru, 0)]) {
      final d = _Dunia(tester)..terpasang = terpasang;
      await tester.pumpWidget(const SizedBox());
      await d.pasang(versiKini: versiKini);
      await d.kembaliKeTab();
      expect(d.ditanya, ditanya, reason: '$versiKini, $terpasang');
      expect(spanduk, findsNothing, reason: '$versiKini, $terpasang');
    }
  });

  testWidgets('paling sering sekali per 15 menit; jawaban yang gagal boleh langsung diulang', (tester) async {
    final d = _Dunia(tester)..terpasang = null;
    await d.pasang();
    await d.kembaliKeTab();
    d.terpasang = _versiKini;
    await d.kembaliKeTab();
    expect(d.ditanya, 2, reason: 'jaringan sering belum tersambung saat ponsel baru dibuka');
    await d.maju(const Duration(minutes: 14, seconds: 59));
    await d.kembaliKeTab();
    expect(d.ditanya, 2);
    await d.maju(const Duration(seconds: 1));
    await d.kembaliKeTab();
    expect(d.ditanya, 3);
  });

  testWidgets('tab yang dibiarkan terbuka memeriksa tiap 30 menit, kecuali selama tersembunyi', (tester) async {
    final d = _Dunia(tester);
    await d.pasang();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await d.maju(const Duration(hours: 1));
    expect(d.ditanya, 0);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await d.maju(const Duration(minutes: 30));
    expect(d.ditanya, 1, reason: 'terlihat di sebelah jendela lain');
    expect(spanduk, findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });

  testWidgets('tidak mengganggu pengerjaan tryout, absen, verifikasi sertifikat, dan layar QR; muncul sesudah keluar', (tester) async {
    final d = _Dunia(tester);
    await d.pasang();
    for (final lokasi in _lokasi.skip(3)) {
      await d.buka(lokasi);
      await d.kembaliKeTab();
      expect(spanduk, findsNothing, reason: lokasi);
      await d.buka('/beranda');
      expect(spanduk, findsOneWidget, reason: 'sesudah $lokasi');
    }
  });

  for (final cara in ['tombol Nanti', 'usapan tutup pembaca layar']) {
    testWidgets('$cara menahannya 3 jam di tab ini, juga sesudah pindah halaman', (tester) async {
      final d = _Dunia(tester);
      await d.pasang();
      await d.kembaliKeTab();
      if (cara == 'tombol Nanti') {
        await d.tekan('Nanti');
      } else {
        tester.semantics.dismiss(find.semantics.byAction(SemanticsAction.dismiss));
        await tester.pumpAndSettle();
      }
      expect(spanduk, findsNothing);
      await d.buka('/admin/program/p1');
      await d.maju(const Duration(hours: 2, minutes: 59));
      await d.kembaliKeTab();
      expect(spanduk, findsNothing);
      await d.maju(const Duration(minutes: 1));
      await d.kembaliKeTab();
      expect(spanduk, findsOneWidget);
    });
  }

  group('Muat ulang', () {
    testWidgets('tanpa isian yang belum disimpan: langsung memuat ulang', (tester) async {
      final d = _Dunia(tester);
      await d.pasang();
      await d.kembaliKeTab();
      await d.tekan('Muat ulang');
      expect(d.dimuatUlang, 1);
    });

    testWidgets('ada isian yang belum disimpan: bertanya dulu, dan browser tidak bertanya lagi', (tester) async {
      final tahan = <bool>[];
      final asli = aturPertanyaanPeramban;
      aturPertanyaanPeramban = tahan.add;
      addTearDown(() => aturPertanyaanPeramban = asli);
      final d = _Dunia(tester);
      await d.pasang();
      final (penanda, pemilik) = (d.penanda, Object());
      penanda.atur(pemilik, true);
      addTearDown(() => penanda.lepas(pemilik));
      await d.kembaliKeTab();

      await d.tekan('Muat ulang');
      expect(find.text('Muat ulang sekarang?'), findsOneWidget);
      expect(find.text('Perubahan yang belum disimpan akan hilang.'), findsOneWidget);
      await d.tekan('Batal');
      expect(d.dimuatUlang, 0);
      expect(tahan, [true]);
      expect(spanduk, findsOneWidget);

      await d.tekan('Muat ulang');
      await tester.tap(find.widgetWithText(FilledButton, 'Muat ulang'));
      await tester.pumpAndSettle();
      expect(d.dimuatUlang, 1);
      expect(tahan, [true, false]);
    });

    testWidgets('formulir pendaftaran: memberi tahu bahwa ketikannya aman dan berkasnya perlu dipilih lagi', (tester) async {
      final d = _Dunia(tester);
      await d.pasang();
      await d.buka('/program/p1/daftar/peserta');
      await d.kembaliKeTab();
      await d.tekan('Muat ulang');
      expect(find.text('Jawaban yang sudah kamu ketik tetap ada. Berkas yang baru dipilih perlu dipilih lagi.'), findsOneWidget);
      await d.tekan('Batal');
      expect(d.dimuatUlang, 0);
    });

    testWidgets('ada tulisan yang belum terkirim: memberi tahu bahwa memuat ulang menghapusnya', (tester) async {
      tulisanTertunda.value = 1;
      addTearDown(() => tulisanTertunda.value = 0);
      final d = _Dunia(tester);
      await d.pasang();
      await d.kembaliKeTab();
      await d.tekan('Muat ulang');
      expect(find.text('Ada perubahan yang belum terkirim ke server. Memuat ulang sekarang akan menghapusnya.'), findsOneWidget);
      await d.tekan('Batal');
      expect(d.dimuatUlang, 0);
    });
  });

  testWidgets('muat di ponsel sempit dengan teks besar', (tester) async {
    tester.view
      ..physicalSize = const Size(320, 568)
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final d = _Dunia(tester);
    await d.pasang();
    await d.kembaliKeTab();
    expect(tester.takeException(), isNull);
    expect(tester.getRect(find.text('halaman /beranda')).top, greaterThan(tester.getRect(find.text('Muat ulang')).bottom));
    expect(tester.getSize(find.widgetWithText(TextButton, 'Muat ulang')).height, greaterThanOrEqualTo(48));
  });

  testWidgets('dipasang di PortalApp', (tester) async {
    await pasangPortal(tester, [GoRoute(path: '/', builder: (context, state) => const Scaffold())]);
    expect(find.byType(PenjagaVersi), findsOneWidget);
  });
}
