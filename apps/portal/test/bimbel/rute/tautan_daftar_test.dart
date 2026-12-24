// Tautan pendaftaran yang dibuka tanpa akun: halaman gerbang menunjukkan langkahnya, membuka mode buat akun, dan tidak
// kehilangan tujuan.

import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/halaman/auth/masuk.dart';
import 'package:portal/halaman/auth/verifikasi_email.dart';
import 'package:portal/layanan/auth.dart';
import 'package:portal/rute_bimbel/alamat_program.dart';
import 'package:portal/rute_bimbel/tujuan_daftar.dart';
import 'package:portal/util/bimbel/draf_form.dart';

class _AuthPalsu implements LayananAuth {
  final List<String> panggilan = [];
  String? lanjutUrl;

  @override
  Future<bool> muatUlang() async => false;

  @override
  Future<void> keluar() async => panggilan.add('keluar');

  @override
  Future<void> keluarTetapKeTujuan() async => panggilan.add('keluarTetapKeTujuan');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FirebaseAuthPalsu implements FirebaseAuth {
  final StreamController<User?> perubahan = StreamController<User?>.broadcast();

  @override
  Stream<User?> authStateChanges() => perubahan.stream;

  @override
  Future<void> signOut() async => perubahan.add(null);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pasang(WidgetTester tester, Widget halaman, {LayananAuth? auth}) async {
  tester.view.physicalSize = const Size(390, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authProvider.overrideWith((ref) => Stream<User?>.value(null)),
        if (auth != null) layananAuthProvider.overrideWithValue(auth),
      ],
      child: MaterialApp(home: halaman),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('tujuanDaftar', () {
    test('mengenali semua bentuk tautan pendaftaran', () {
      expect(tujuanDaftar('/program/p1/daftar/peserta')!.judul, 'Daftar sebagai peserta');
      expect(tujuanDaftar('/program/p1/daftar/tentor?ke=%2Fabsen%3Fp%3Dp1')!.judul, 'Daftar sebagai tentor');
      expect(tujuanDaftar('/daftar/fasilitator')!.judul, 'Daftar sebagai fasilitator');
      expect(tujuanDaftar('/program/p1')!.judul, 'Daftar program');
      expect(tujuanDaftar('/absen?p=p1&k=abc')!.langkahAkhir, 'Absen');
    });

    test('menyebut nama program dari alamat tetapnya, juga bila dibuka lewat id dokumen', () {
      expect(tujuanDaftar('/program/seminar-ayo-kuliah-2027')!.judul, 'Daftar Seminar Ayo Kuliah 2027');
      expect(tujuanDaftar('/program/${alamatProgram['seminar-ayo-kuliah-2027']}')!.judul, 'Daftar Seminar Ayo Kuliah 2027');
      expect(tujuanDaftar('/program/bimbel-ayo-kuliah-2027')!.judul, 'Daftar Bimbel Ayo Kuliah 2027');
      expect(tujuanDaftar('/program/bimbel-ayo-kuliah-2027/daftar/peserta')!.judul, 'Daftar sebagai peserta Bimbel Ayo Kuliah 2027');
      expect(tujuanDaftar('/program/seminar-lain-2027')!.judul, 'Daftar program');
    });

    test('bukan tautan pendaftaran', () {
      for (final ke in [null, '', '/', '/daftar', '/beranda', '/program/p1/daftar/admin', '/absen', '/absen?p=p1&s=s1', '//jahat.com/daftar/peserta']) {
        expect(tujuanDaftar(ke), isNull, reason: '$ke');
      }
    });

    test('urlLanjut memakai alamat portal dan membuang token QR', () {
      final basis = Uri.parse('https://portal.contoh/verifikasi-email');
      expect(urlLanjut('/program/p1/daftar/peserta', basis), 'https://portal.contoh/program/p1/daftar/peserta');
      expect(urlLanjut('/absen?p=p1&k=rahasia', basis), 'https://portal.contoh/absen?p=p1');
      expect(urlLanjut('/beranda', basis), isNull);
      expect(urlLanjut('/daftar/peserta', Uri.parse('file:///tmp')), isNull);
    });
  });

  group('halaman masuk', () {
    testWidgets('lewat tautan pendaftaran: mode buat akun dengan langkah', (tester) async {
      await _pasang(tester, const HalamanMasuk(ke: '/program/p1/daftar/peserta', browserDalamAplikasi: false));
      expect(find.byKey(const ValueKey('langkah-daftar')), findsOneWidget);
      expect(find.text('1. Buat akun'), findsOneWidget);
      expect(find.text('Daftar dengan Google'), findsOneWidget);
      expect(find.text('Sudah punya akun? Masuk'), findsOneWidget);
    });

    testWidgets('tanpa tautan pendaftaran: mode masuk tanpa langkah', (tester) async {
      await _pasang(tester, const HalamanMasuk(browserDalamAplikasi: false));
      expect(find.byKey(const ValueKey('langkah-daftar')), findsNothing);
      expect(find.text('Masuk dengan Google'), findsOneWidget);
    });

    testWidgets('menyebut pengelola serta tautan privasi, bantuan, dan website', (tester) async {
      await _pasang(tester, const HalamanMasuk(ke: '/program/seminar-ayo-kuliah-2027', browserDalamAplikasi: false));
      expect(find.text('Portal Ayo Kuliah'), findsOneWidget);
      expect(find.text('Daftar Seminar Ayo Kuliah 2027'), findsOneWidget);
      expect(find.text('Gratis. Dikelola Komunitas Kertas Kosong.'), findsOneWidget);
      for (final label in ['Kebijakan Privasi', 'Bantuan', 'kertaskosong.id']) {
        final tombol = find.widgetWithText(TextButton, label);
        expect(tombol, findsOneWidget, reason: label);
        expect(tester.widget<TextButton>(tombol).onPressed, isNotNull, reason: label);
      }
    });
  });

  group('verifikasi email', () {
    testWidgets('salah email di tengah pendaftaran mempertahankan tujuan', (tester) async {
      final auth = _AuthPalsu();
      await _pasang(tester, const HalamanVerifikasiEmail(ke: '/daftar/peserta'), auth: auth);
      await tester.tap(find.text('Salah email? Keluar dan daftar lagi'));
      await tester.pump();
      expect(auth.panggilan, ['keluarTetapKeTujuan']);
    });

    testWidgets('di luar pendaftaran keluar biasa', (tester) async {
      final auth = _AuthPalsu();
      await _pasang(tester, const HalamanVerifikasiEmail(), auth: auth);
      await tester.tap(find.text('Salah email? Keluar dan daftar lagi'));
      await tester.pump();
      expect(auth.panggilan, ['keluar']);
    });
  });

  test('keluarTetapKeTujuan tidak menandai baruKeluar', () async {
    final firebase = _FirebaseAuthPalsu();
    addTearDown(firebase.perubahan.close);
    final layanan = LayananAuth(firebase, penyimpanDraf: PenyimpanDrafMemori({}));
    await layanan.keluarTetapKeTujuan();
    expect(layanan.baruKeluar, isFalse);
    await layanan.keluar();
    expect(layanan.baruKeluar, isTrue);
  });
}
