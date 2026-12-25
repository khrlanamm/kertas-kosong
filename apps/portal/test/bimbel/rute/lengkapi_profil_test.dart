import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/providers_bimbel.dart' show fungsiBimbelProvider;
import 'package:portal/data/model.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/data/wilayah.dart';
import 'package:portal/halaman/auth/lengkapi_profil.dart';
import 'package:portal/rute_bimbel/rute_path.dart';
import 'package:portal/util/bimbel/suntingan_belum_disimpan.dart';

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import '../daftar/bantu_daftar.dart' show fotoAkunKosong, penggunaLengkap, siapkanLokal;
import '../privasi/bantu_privasi.dart' show AuthLayananPalsu;
import 'bantu_rute.dart';

/// Akun Google: namanya sudah terisi di formulir.
class _Akun extends UserPalsu {
  _Akun() : super(uidPesertaContoh);

  @override
  String? get displayName => 'Rani Contoh';
}

typedef _Pasangan = ({GoRouter router, AuthLayananPalsu auth, PenandaSuntingan penanda});

/// Pasang halaman gerbang profil. [profil] null berarti akunnya belum pernah mengisi profil.
Future<_Pasangan> _pasang(WidgetTester tester, {Pengguna? profil, String lokasi = Rute.lengkapiProfil}) async {
  final auth = AuthLayananPalsu();
  final router = GoRouter(
    initialLocation: lokasi,
    routes: [
      GoRoute(path: Rute.lengkapiProfil, builder: (context, state) => HalamanLengkapiProfil(ke: state.uri.queryParameters['ke'])),
      for (final p in [Rute.dataSaya, '/masuk']) GoRoute(path: p, builder: (context, state) => Scaffold(appBar: AppBar(), body: Text('tujuan ${state.uri}'))),
    ],
  );
  await pasangRouter(tester, router, [
    authProvider.overrideWith((ref) => Stream.value(_Akun())),
    penggunaPalsu(profil),
    layananAuthProvider.overrideWithValue(auth),
    fungsiBimbelProvider.overrideWithValue(FakeFungsiBimbel()..atur(Kontrak.callableAmbilFoto, fotoAkunKosong, aksi: Kontrak.aksiAmbilFotoAkun)),
    wilayahProvider.overrideWith((ref) => wilayahContoh),
    jamTetap(waktuAktif),
  ]);
  final penanda = ProviderScope.containerOf(tester.element(find.byType(HalamanLengkapiProfil))).read(suntinganBelumDisimpanProvider);
  return (router: router, auth: auth, penanda: penanda);
}

Future<void> _ketuk(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Finder get _keluar => find.descendant(of: find.byType(AppBar), matching: find.text('Keluar'));

Future<void> _isiInstagram(WidgetTester tester) async {
  final kolom = find.byKey(const ValueKey('profil-instagram'));
  await tester.ensureVisible(kolom);
  await tester.enterText(kolom, 'akun.baru');
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(siapkanLokal);

  group('tombol Keluar', () {
    testWidgets('sudah ada isian: bertanya; Batal membiarkan isian, Keluar mengeluarkan akun sekali', (tester) async {
      final h = await _pasang(tester);
      await _isiInstagram(tester);
      await _ketuk(tester, _keluar);
      expect(find.text('Keluar tanpa menyimpan?'), findsOneWidget);
      await _ketuk(tester, find.text('Batal'));
      expect(h.auth.keluarDipanggil, 0);
      expect(find.text('akun.baru'), findsOneWidget);

      await _ketuk(tester, _keluar);
      await _ketuk(tester, find.widgetWithText(FilledButton, 'Keluar'));
      expect(h.auth.keluarDipanggil, 1);
    });

    testWidgets('formulir belum disentuh: langsung keluar, dengan atau tanpa profil lama', (tester) async {
      for (final profil in [null, penggunaLengkap(tanpaIsi: true)]) {
        final h = await _pasang(tester, profil: profil);
        await _ketuk(tester, _keluar);
        expect(find.byType(AlertDialog), findsNothing, reason: '${profil?.nama}');
        expect(h.auth.keluarDipanggil, 1, reason: '${profil?.nama}');
      }
    });

    testWidgets('dari tautan pendaftaran: tujuannya tetap dibawa, juga sesudah bertanya', (tester) async {
      final h = await _pasang(tester, lokasi: '${Rute.lengkapiProfil}?ke=%2Fdaftar%2Fpeserta');
      await _ketuk(tester, _keluar);
      expect(h.auth.keluarTetapDipanggil, 1);
      await _isiInstagram(tester);
      await _ketuk(tester, _keluar);
      await _ketuk(tester, find.widgetWithText(FilledButton, 'Keluar'));
      expect(h.auth.keluarTetapDipanggil, 2);
      expect(h.auth.keluarDipanggil, 0);
    });

    testWidgets('halamannya ditinggalkan: isiannya tidak lagi menahan apa pun', (tester) async {
      final h = await _pasang(tester);
      await _isiInstagram(tester);
      expect(h.penanda.ada, isTrue);
      h.router.go('/masuk');
      await tester.pumpAndSettle();
      expect(find.byType(HalamanLengkapiProfil), findsNothing);
      expect(h.penanda.ada, isFalse);
    });
  });

  testWidgets('isi otomatis browser untuk nama, nomor WhatsApp, dan kode pos; username Instagram tidak dibetulkan ejaannya', (tester) async {
    await _pasang(tester);
    EditableText kolom(String kunci) =>
        tester.widget<EditableText>(find.descendant(of: find.byKey(ValueKey(kunci)), matching: find.byType(EditableText)));
    expect(kolom('profil-nama').autofillHints, [AutofillHints.name]);
    expect(kolom('profil-nohp').autofillHints, [AutofillHints.telephoneNumber]);
    expect(kolom('profil-kodepos').autofillHints, [AutofillHints.postalCode]);
    expect(kolom('profil-nama').autocorrect, isTrue);
    expect(kolom('profil-instagram').autocorrect, isFalse);
    expect(kolom('profil-instagram').enableSuggestions, isFalse);
  });

  group('jalan ke Data saya', () {
    testWidgets('belum pernah mengisi profil: tombolnya membuka bagian hapus akun', (tester) async {
      final h = await _pasang(tester);
      await _ketuk(tester, find.text('Tidak jadi memakai portal? Hapus akun ini'));
      expect(h.router.state.uri.toString(), Rute.dataSayaBagian('hapus-akun'));
    });

    testWidgets('profil sudah ada tetapi belum lengkap: melihat, mengunduh, atau menghapus data', (tester) async {
      final h = await _pasang(tester, profil: penggunaLengkap(tanpaIsi: true));
      expect(find.text('Tidak jadi memakai portal? Hapus akun ini'), findsNothing);
      await _ketuk(tester, find.text('Lihat, unduh, atau hapus data saya'));
      expect(h.router.state.uri.toString(), Rute.dataSaya);
    });
  });
}
