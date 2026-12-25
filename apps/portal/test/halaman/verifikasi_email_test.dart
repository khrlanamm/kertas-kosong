import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/halaman/auth/verifikasi_email.dart';
import 'package:portal/layanan/auth.dart';
import 'package:portal/widget/spanduk.dart';

import '../bimbel/bantu/fixture_bimbel.dart';

// Halaman verifikasi email: hasil pengiriman email yang datang sesudah halamannya tampil, dan pemeriksaan saat tab kembali aktif.
// Tombol "Salah email?" ada di test/bimbel/rute/tautan_daftar_test.dart.

class _AuthPalsu implements LayananAuth {
  @override
  final ValueNotifier<KirimVerifikasi> kirimVerifikasiStatus = ValueNotifier(KirimVerifikasi.mengirim);

  int muatUlangDipanggil = 0;

  @override
  Future<bool> muatUlang() async {
    muatUlangDipanggil++;
    return false;
  }

  @override
  Future<void> kirimVerifikasi({String? lanjutUrl}) async => kirimVerifikasiStatus.value = KirimVerifikasi.terkirim;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<_AuthPalsu> _pasang(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = _AuthPalsu();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authProvider.overrideWith((ref) => Stream<User?>.value(UserPalsu('uid-baru'))),
        layananAuthProvider.overrideWithValue(auth),
      ],
      child: const MaterialApp(home: HalamanVerifikasiEmail()),
    ),
  );
  await tester.pumpAndSettle();
  return auth;
}

void main() {
  final spanduk = find.widgetWithText(Spanduk, 'Email verifikasi belum terkirim. Tekan "Kirim ulang email".');
  final dikirim = find.textContaining('Kami mengirim tautan verifikasi ke');

  testWidgets('pengiriman yang gagal sesudah halamannya tampil diberitahukan, dan hilang sesudah kirim ulang berhasil', (tester) async {
    final auth = await _pasang(tester);
    expect(spanduk, findsNothing);
    expect(dikirim, findsOneWidget);

    auth.kirimVerifikasiStatus.value = KirimVerifikasi.gagal;
    await tester.pumpAndSettle();
    expect(spanduk, findsOneWidget);
    expect(dikirim, findsNothing, reason: 'tidak ada email yang dikirim');
    expect(find.textContaining('Kami perlu memastikan '), findsOneWidget);

    await tester.tap(find.text('Kirim ulang email'));
    await tester.pumpAndSettle();
    expect(spanduk, findsNothing);
    expect(dikirim, findsOneWidget);
  });

  testWidgets('terkirim atau belum diketahui: tanpa spanduk', (tester) async {
    final auth = await _pasang(tester);
    for (final status in [KirimVerifikasi.terkirim, KirimVerifikasi.belumTahu]) {
      auth.kirimVerifikasiStatus.value = status;
      await tester.pumpAndSettle();
      expect(spanduk, findsNothing, reason: '$status');
      expect(dikirim, findsOneWidget, reason: '$status');
    }
  });

  testWidgets('kembali ke tab ini sesudah membuka tautan di email: status akun diperiksa sekali tanpa menekan tombol', (tester) async {
    final auth = await _pasang(tester);
    expect(auth.muatUlangDipanggil, 1, reason: 'sekali saat halaman dibuka');
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(auth.muatUlangDipanggil, 2);
  });
}
