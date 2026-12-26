import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/teks_persetujuan.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/halaman/auth/masuk.dart';
import 'package:portal/konfigurasi.dart';
import 'package:portal/layanan/auth.dart';
import 'package:portal/widget/bimbel/bersama/provider_bersama.dart' show pembukaTautanProvider;
import 'package:portal/widget/spanduk.dart';

// Halaman masuk dan daftar akun: pesan galat, berpindah mode, lupa kata sandi, dan isi otomatis browser. Mode awal menurut
// tautan yang dibuka ada di test/bimbel/rute/tautan_daftar_test.dart.

class _GalatAuth implements FirebaseAuthException {
  const _GalatAuth(this.code);

  @override
  final String code;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _AuthPalsu implements LayananAuth {
  _AuthPalsu({this.daftarLagi = false, this.galat});

  @override
  final bool daftarLagi;
  Object? galat;
  final List<String> panggilan = [];

  Future<void> _catat(String nama) async {
    panggilan.add(nama);
    if (galat case final g?) throw g;
  }

  @override
  Future<void> masukEmail(String email, String sandi) => _catat('masuk');

  @override
  Future<void> daftarEmail(String email, String sandi, {String? lanjutUrl}) => _catat('daftar');

  @override
  Future<void> aturUlangSandi(String email) => _catat('aturUlang');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _emailSalah = 'Masukkan email yang valid.';
const _sandiPendek = 'Kata sandi minimal 8 karakter.';

final _email = find.widgetWithText(TextFormField, 'Email');
final _sandi = find.widgetWithText(TextFormField, 'Kata sandi');
final _keMasuk = find.text('Sudah punya akun? Masuk');
final _keDaftar = find.text('Belum punya akun? Daftar');

/// [buka]: pembuka tautan palsu untuk kaki halaman.
Future<void> _pasang(WidgetTester tester, _AuthPalsu auth, {double lebar = 390, Future<bool> Function(String url)? buka}) async {
  tester.view.physicalSize = Size(lebar, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authProvider.overrideWith((ref) => Stream<User?>.value(null)),
        layananAuthProvider.overrideWithValue(auth),
        if (buka != null) pembukaTautanProvider.overrideWithValue(buka),
      ],
      child: const MaterialApp(home: HalamanMasuk(browserDalamAplikasi: false)),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tekan(WidgetTester tester, Finder tombol) async {
  await tester.tap(tombol);
  await tester.pumpAndSettle();
}

Future<void> _tulis(WidgetTester tester, Finder kolom, String isi) async {
  await tester.enterText(kolom, isi);
  await tester.pumpAndSettle();
}

EditableText _kolom(WidgetTester tester, Finder kolom) => tester.widget<EditableText>(find.descendant(of: kolom, matching: find.byType(EditableText)));

String _isi(WidgetTester tester, Finder kolom) => _kolom(tester, kolom).controller.text;

void main() {
  group('pesan galat', () {
    testWidgets('berpindah mode membersihkan galat kolom dan spanduk, isiannya tetap', (tester) async {
      final auth = _AuthPalsu(galat: const _GalatAuth('invalid-credential'));
      await _pasang(tester, auth);
      await _tekan(tester, _keDaftar);
      await _tulis(tester, _email, 'budi@contoh.id');
      await _tulis(tester, _sandi, 'tujuhhu');
      await _tekan(tester, find.widgetWithText(FilledButton, 'Daftar'));
      expect(find.text(_sandiPendek), findsOneWidget);

      await _tekan(tester, _keMasuk);
      expect(find.text(_sandiPendek), findsNothing);
      expect(_isi(tester, _email), 'budi@contoh.id');
      expect(_isi(tester, _sandi), 'tujuhhu');

      await _tekan(tester, find.widgetWithText(FilledButton, 'Masuk'));
      expect(auth.panggilan, ['masuk']);
      expect(find.byType(Spanduk), findsOneWidget);
      await _tekan(tester, _keDaftar);
      expect(find.byType(Spanduk), findsNothing);
      expect(_isi(tester, _email), 'budi@contoh.id');
    });

    testWidgets('mendaftar dengan email yang sudah punya akun: halaman berpindah ke mode Masuk, isian dan pesannya tetap (A-200)', (tester) async {
      final auth = _AuthPalsu(galat: const _GalatAuth('email-already-in-use'));
      await _pasang(tester, auth);
      await _tekan(tester, _keDaftar);
      await _tulis(tester, _email, 'budi@contoh.id');
      await _tulis(tester, _sandi, 'delapan8');
      await _tekan(tester, find.widgetWithText(FilledButton, 'Daftar'));
      expect(auth.panggilan, ['daftar']);
      expect(find.text('Email ini sudah terdaftar. Silakan masuk.'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Masuk'), findsOneWidget);
      expect(find.text('Lupa kata sandi'), findsOneWidget);
      expect(_isi(tester, _email), 'budi@contoh.id');
      expect(_isi(tester, _sandi), 'delapan8');

      auth.galat = null;
      await _tekan(tester, find.widgetWithText(FilledButton, 'Masuk'));
      expect(auth.panggilan, ['daftar', 'masuk']);
      expect(find.byType(Spanduk), findsNothing);
    });

    testWidgets('pendaftaran akun yang gagal karena sebab lain tetap di mode Daftar', (tester) async {
      await _pasang(tester, _AuthPalsu(galat: const _GalatAuth('weak-password')));
      await _tekan(tester, _keDaftar);
      await _tulis(tester, _email, 'budi@contoh.id');
      await _tulis(tester, _sandi, 'delapan8');
      await _tekan(tester, find.widgetWithText(FilledButton, 'Daftar'));
      expect(find.byType(Spanduk), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Daftar'), findsOneWidget);
    });

    testWidgets('galat kolom baru diperiksa ulang sesudah kiriman pertama ditolak, dan hilang begitu isiannya benar', (tester) async {
      await _pasang(tester, _AuthPalsu());
      await _tekan(tester, _keDaftar);
      await _tulis(tester, _email, 'bu');
      expect(find.text(_emailSalah), findsNothing, reason: 'belum dikirim');

      await _tekan(tester, find.widgetWithText(FilledButton, 'Daftar'));
      expect(find.text(_emailSalah), findsOneWidget);
      expect(find.text(_sandiPendek), findsOneWidget);
      await _tulis(tester, _email, 'budi@contoh.id');
      expect(find.text(_emailSalah), findsNothing);
      expect(find.text(_sandiPendek), findsOneWidget, reason: 'kata sandinya memang masih kosong');
      await _tulis(tester, _sandi, 'delapan8');
      expect(find.text(_sandiPendek), findsNothing);

      // Mode lain mulai dari awal lagi.
      await _tekan(tester, _keMasuk);
      await _tulis(tester, _email, 'bu');
      expect(find.text(_emailSalah), findsNothing);
    });
  });

  testWidgets('sesudah "Salah email? Keluar dan daftar lagi" halaman terbuka di mode Daftar', (tester) async {
    await _pasang(tester, _AuthPalsu(daftarLagi: true));
    expect(find.widgetWithText(FilledButton, 'Daftar'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await _pasang(tester, _AuthPalsu());
    expect(find.widgetWithText(FilledButton, 'Masuk'), findsOneWidget);
  });

  group('lupa kata sandi', () {
    final tombol = find.text('Lupa kata sandi');

    testWidgets('email yang belum punya akun: pesannya tentang akun itu, bukan kata sandi', (tester) async {
      await _pasang(tester, _AuthPalsu(galat: const _GalatAuth('user-not-found')));
      await _tulis(tester, _email, 'budi@contoh.id');
      await _tekan(tester, tombol);
      expect(find.text('Belum ada akun dengan email ini. Periksa ejaannya, atau tekan Daftar.'), findsOneWidget);
      expect(find.textContaining('kata sandi salah'), findsNothing);
    });

    testWidgets('berhasil: kabarnya menetap di formulir, tidak memastikan emailnya terdaftar, dan hilang saat berpindah mode', (tester) async {
      final auth = _AuthPalsu();
      await _pasang(tester, auth);
      await _tulis(tester, _email, ' budi@contoh.id ');
      await _tekan(tester, tombol);
      final kabar = find.widgetWithText(
        Spanduk,
        'Kalau email ini terdaftar, tautan untuk mengatur ulang kata sandi sudah dikirim ke budi@contoh.id. Periksa juga folder Spam.',
      );
      expect(auth.panggilan, ['aturUlang']);
      await tester.pump(const Duration(seconds: 20));
      expect(kabar, findsOneWidget);
      await _tekan(tester, _keDaftar);
      expect(kabar, findsNothing);
    });

    testWidgets('galat yang tidak dikenal tidak menampilkan kodenya', (tester) async {
      await _pasang(tester, _AuthPalsu(galat: const _GalatAuth('internal-error')));
      await _tulis(tester, _email, 'budi@contoh.id');
      await _tekan(tester, tombol);
      expect(find.textContaining('internal-error'), findsNothing);
      expect(find.text('Belum berhasil. Muat ulang halaman, lalu coba lagi.'), findsOneWidget);
    });
  });

  testWidgets('email dan kata sandi satu kelompok isi otomatis, dan tetap kelompok yang sama saat berpindah mode', (tester) async {
    await _pasang(tester, _AuthPalsu());
    AutofillGroupState kelompok(Finder kolom) => AutofillGroup.maybeOf(tester.element(find.descendant(of: kolom, matching: find.byType(EditableText))))!;

    final awal = kelompok(_email);
    expect(kelompok(_sandi), same(awal));
    expect(_kolom(tester, _email).autofillHints, [AutofillHints.username, AutofillHints.email]);
    expect(_kolom(tester, _sandi).autofillHints, [AutofillHints.password]);
    await _tekan(tester, _keDaftar);
    expect(kelompok(_email), same(awal), reason: 'kelompok yang dilepas membuat browser menawarkan menyimpan kata sandi yang belum dipakai');
    expect(kelompok(_sandi), same(awal));
    expect(_kolom(tester, _sandi).autofillHints, [AutofillHints.newPassword]);
  });

  testWidgets('kolom email tidak dibetulkan ejaannya oleh papan ketik ponsel', (tester) async {
    await _pasang(tester, _AuthPalsu());
    expect(_kolom(tester, _email).autocorrect, isFalse);
    expect(_kolom(tester, _email).enableSuggestions, isFalse);
  });

  testWidgets('tanpa tautan pendaftaran: kalimat pembuka menyebut seminar di kedua mode, juga di panel layar lebar', (tester) async {
    await _pasang(tester, _AuthPalsu(), lebar: 1280);
    expect(find.text('Masuk untuk mengikuti seminar, bimbel, dan tryout.'), findsOneWidget);
    expect(find.text('Satu akun untuk seminar, kelas bimbel, dan tryout.'), findsOneWidget);
    await _tekan(tester, _keDaftar);
    expect(find.text('Buat akun untuk mengikuti seminar, bimbel, dan tryout.'), findsOneWidget);
  });

  group('tautan di kaki halaman', () {
    testWidgets('membuka halaman website di tab baru', (tester) async {
      final dibuka = <String>[];
      await _pasang(tester, _AuthPalsu(), buka: (url) async {
        dibuka.add(url);
        return true;
      });
      for (final label in ['Kebijakan Privasi', 'Bantuan', 'kertaskosong.id']) {
        await tester.ensureVisible(find.text(label));
        await _tekan(tester, find.text(label));
      }
      expect(dibuka, [TeksPersetujuan.urlPrivasi, '${Konfigurasi.urlWebsite}/kontak', Konfigurasi.urlWebsite]);
      expect(find.byType(SnackBar), findsNothing);
    });

    for (final (nama, buka) in <(String, Future<bool> Function(String))>[('ditolak browser', (_) async => false), ('gagal', (_) async => throw Exception('uji'))]) {
      testWidgets('$nama: pesannya sama dengan tautan lain di portal', (tester) async {
        await _pasang(tester, _AuthPalsu(), buka: buka);
        await tester.ensureVisible(find.text('Bantuan'));
        await _tekan(tester, find.text('Bantuan'));
        expect(find.text('Tautan tidak bisa dibuka. Coba lagi.'), findsOneWidget);
      });
    }
  });
}
