import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/app.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/model.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/halaman/auth/masuk.dart';
import 'package:portal/layanan/auth.dart';
import 'package:portal/layanan/repo.dart';
import 'package:portal/rute.dart' show ruteProvider;
import 'package:portal/util/bimbel/draf_form.dart';
import 'package:portal/widget/penjaga_akun.dart';

import '../bimbel/bantu/fake_fungsi_bimbel.dart';
import '../bimbel/bantu/fake_repo_bimbel.dart';
import '../bimbel/bantu/fixture_bimbel.dart';
import '../bimbel/rute/bantu_rute.dart';

// Akun yang dihapus dari perangkat lain (A-219): profilnya hilang selagi akun di perangkat ini masih masuk. PenjagaAkun
// memeriksa ke Firebase Auth, lalu mengeluarkan orangnya dengan pesan. Akun Auth baru hilang sesaat sesudah profilnya, jadi
// pemeriksaan diulang; profil yang kosong karena sebab lain tidak boleh mengeluarkan siapa pun.

/// Akun palsu: [hasil] adalah jawaban `reload()` berurutan (null: berhasil, selain itu dilempar); yang terakhir berulang.
class _AkunPalsu extends UserPalsu {
  _AkunPalsu(super.uid, this.hasil);

  final List<Object?> hasil;
  int dimuatUlang = 0;

  /// Dijalankan dan ditunggu sebelum `reload()` menjawab.
  FutureOr<void> Function()? saatDimuatUlang;

  @override
  String? get displayName => 'Rani Contoh';

  @override
  String? get photoURL => null;

  @override
  Future<void> reload() async {
    final jawaban = hasil[dimuatUlang < hasil.length ? dimuatUlang : hasil.length - 1];
    dimuatUlang++;
    await saatDimuatUlang?.call();
    if (jawaban != null) throw jawaban;
  }
}

/// `FirebaseAuth` palsu: akun yang sedang masuk dan aliran perubahannya.
class _FirebaseAuthPalsu implements FirebaseAuth {
  _FirebaseAuthPalsu(this.currentUser);

  final StreamController<User?> _perubahan = StreamController<User?>.broadcast();
  int keluarDipanggil = 0;

  @override
  User? currentUser;

  @override
  Stream<User?> authStateChanges() async* {
    yield currentUser;
    yield* _perubahan.stream;
  }

  @override
  Future<void> signOut() async {
    keluarDipanggil++;
    ganti(null);
  }

  void ganti(User? akun) {
    currentUser = akun;
    _perubahan.add(akun);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// `Repo` palsu: hanya dokumen profil.
class _RepoPalsu implements Repo {
  final StreamController<Pengguna?> profil = StreamController<Pengguna?>.broadcast();

  @override
  Stream<Pengguna?> pantauPengguna(String uid) => profil.stream;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

typedef _Dunia = ({_FirebaseAuthPalsu auth, LayananAuth layanan, _RepoPalsu repo});

const _uid = 'uid-dua-perangkat';
const _pesan = 'Akun ini sudah dihapus.';

FirebaseAuthException _galat(String kode) => FirebaseAuthException(code: kode);

/// Pasang [PenjagaAkun] di atas halaman kosong, dengan `LayananAuth` asli di atas `FirebaseAuth` palsu.
Future<_Dunia> _pasang(WidgetTester tester, User? akun) async {
  final auth = _FirebaseAuthPalsu(akun);
  final repo = _RepoPalsu();
  final layanan = LayananAuth(auth, penyimpanDraf: PenyimpanDrafMemori());
  await tester.pumpWidget(
    ProviderScope(
      retry: (jumlah, galat) => null,
      overrides: [layananAuthProvider.overrideWithValue(layanan), repoProvider.overrideWithValue(repo)],
      child: MaterialApp(
        builder: (context, child) => PenjagaAkun(child: child!),
        home: const Scaffold(body: Text('Beranda')),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return (auth: auth, layanan: layanan, repo: repo);
}

Future<void> _profil(WidgetTester tester, _Dunia dunia, Pengguna? profil) async {
  dunia.repo.profil.add(profil);
  await tester.pump();
  await tester.pump();
}

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('PenjagaAkun', () {
    testWidgets('profil hilang dan akunnya sudah dihapus: keluar dan diberi tahu', (tester) async {
      final akun = _AkunPalsu(_uid, [_galat('user-not-found')]);
      final dunia = await _pasang(tester, akun);
      await _profil(tester, dunia, penggunaContoh(uid: _uid));
      expect(akun.dimuatUlang, 0, reason: 'selama profilnya ada, tidak ada yang diperiksa');

      await _profil(tester, dunia, null);
      await tester.pump();
      expect(dunia.auth.keluarDipanggil, 1);
      expect(dunia.layanan.baruKeluar, isTrue, reason: 'halaman masuk tidak membawa alamat halaman terakhir');
      expect(find.text(_pesan), findsOneWidget);
    });

    testWidgets('akun Auth baru hilang pada pemeriksaan ketiga: tetap keluar', (tester) async {
      final akun = _AkunPalsu(_uid, [null, null, _galat('user-token-expired')]);
      final dunia = await _pasang(tester, akun);
      await _profil(tester, dunia, penggunaContoh(uid: _uid));
      await _profil(tester, dunia, null);
      expect((akun.dimuatUlang, dunia.auth.keluarDipanggil), (1, 0));
      await tester.pump(const Duration(seconds: 3));
      expect((akun.dimuatUlang, dunia.auth.keluarDipanggil), (2, 0));
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      expect((akun.dimuatUlang, dunia.auth.keluarDipanggil), (3, 1));
      expect(find.text(_pesan), findsOneWidget);
    });

    testWidgets('akun sudah dikeluarkan SDK Auth saat diperiksa (web): pesannya tetap tampil', (tester) async {
      final akun = _AkunPalsu(_uid, [_galat('user-token-expired')]);
      final dunia = await _pasang(tester, akun);
      akun.saatDimuatUlang = () => dunia.auth.ganti(null);
      await _profil(tester, dunia, penggunaContoh(uid: _uid));
      await _profil(tester, dunia, null);
      await tester.pump();
      expect(find.text(_pesan), findsOneWidget);
    });

    testWidgets('akunnya masih ada: berhenti sesudah tiga kali, tidak dikeluarkan', (tester) async {
      final akun = _AkunPalsu(_uid, [null]);
      final dunia = await _pasang(tester, akun);
      await _profil(tester, dunia, penggunaContoh(uid: _uid));
      await _profil(tester, dunia, null);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(seconds: 3));
      }
      expect((akun.dimuatUlang, dunia.auth.keluarDipanggil), (3, 0));
      expect(find.text(_pesan), findsNothing);
      expect(dunia.layanan.baruKeluar, isFalse, reason: 'sesi yang berakhir nanti tetap kembali ke halaman terakhir');
    });

    testWidgets('galat lain (luring, server sibuk) tidak mengeluarkan siapa pun', (tester) async {
      final akun = _AkunPalsu(_uid, [_galat('network-request-failed'), _galat('internal-error'), StateError('lain')]);
      final dunia = await _pasang(tester, akun);
      await _profil(tester, dunia, penggunaContoh(uid: _uid));
      await _profil(tester, dunia, null);
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(seconds: 3));
      }
      expect((akun.dimuatUlang, dunia.auth.keluarDipanggil), (3, 0));
      expect(find.text(_pesan), findsNothing);
      expect(dunia.layanan.baruKeluar, isFalse);
    });

    testWidgets('orangnya menekan Keluar selagi akunnya diperiksa: tanda dari tombol itu tidak ikut dicabut', (tester) async {
      final akun = _AkunPalsu(_uid, [null]);
      final dunia = await _pasang(tester, akun);
      akun.saatDimuatUlang = () => unawaited(dunia.layanan.keluar());
      await _profil(tester, dunia, penggunaContoh(uid: _uid));
      await _profil(tester, dunia, null);
      await tester.pump();
      expect((akun.dimuatUlang, dunia.auth.keluarDipanggil), (1, 1));
      expect(dunia.layanan.baruKeluar, isTrue);
      expect(find.text(_pesan), findsNothing);
      await tester.pump(const Duration(seconds: 10));
      expect(akun.dimuatUlang, 1, reason: 'tidak ada lagi akun yang diperiksa');
    });

    testWidgets('akun baru yang belum punya profil tidak diperiksa', (tester) async {
      final akun = _AkunPalsu(_uid, [_galat('user-not-found')]);
      final dunia = await _pasang(tester, akun);
      await _profil(tester, dunia, null);
      await tester.pump(const Duration(seconds: 10));
      expect((akun.dimuatUlang, dunia.auth.keluarDipanggil), (0, 0));
    });

    testWidgets('tombol Keluar: profil ikut kosong, tetapi tidak ada yang diperiksa dan tidak ada pesan', (tester) async {
      final akun = _AkunPalsu(_uid, [_galat('user-not-found')]);
      final dunia = await _pasang(tester, akun);
      await _profil(tester, dunia, penggunaContoh(uid: _uid));
      await dunia.layanan.keluar();
      await tester.pump();
      await tester.pump(const Duration(seconds: 10));
      expect((akun.dimuatUlang, dunia.auth.keluarDipanggil), (0, 1));
      expect(find.text(_pesan), findsNothing);
    });

    testWidgets('berganti akun selagi menunggu: akun baru tidak diperiksa dan tidak dikeluarkan', (tester) async {
      final akun = _AkunPalsu(_uid, [null, _galat('user-not-found')]);
      final lain = _AkunPalsu('uid-lain', [_galat('user-not-found')]);
      final dunia = await _pasang(tester, akun);
      await _profil(tester, dunia, penggunaContoh(uid: _uid));
      await _profil(tester, dunia, null);
      dunia.auth.ganti(lain);
      await tester.pump(const Duration(seconds: 10));
      expect((akun.dimuatUlang, lain.dimuatUlang, dunia.auth.keluarDipanggil), (1, 0, 0));
      expect(find.text(_pesan), findsNothing);
    });

    testWidgets('penjaga dilepas selagi menunggu: tidak ada pemeriksaan tertinggal', (tester) async {
      final akun = _AkunPalsu(_uid, [null]);
      final dunia = await _pasang(tester, akun);
      await _profil(tester, dunia, penggunaContoh(uid: _uid));
      await _profil(tester, dunia, null);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 10));
      expect(akun.dimuatUlang, 1);
    });
  });

  // Di web, SDK Auth mengeluarkan akun yang sudah dihapus di dalam `reload()`, sebelum galatnya sampai ke portal; di platform lain
  // galatnya yang lebih dulu. Keduanya harus sampai di halaman masuk yang sama.
  for (final (urutan, dikeluarkanSdk) in [('galat reload() lebih dulu', false), ('SDK Auth mengeluarkannya lebih dulu', true)]) {
    testWidgets('PortalApp: akun yang dihapus dari perangkat lain kembali ke halaman masuk dengan pesannya, $urutan', (tester) async {
      final akun = _AkunPalsu(_uid, [_galat('user-token-expired')]);
      final auth = _FirebaseAuthPalsu(akun);
      if (dikeluarkanSdk) {
        // Router sudah menerima peristiwa keluarnya sebelum galat reload() sampai.
        akun.saatDimuatUlang = () {
          auth.ganti(null);
          return Future<void>.delayed(const Duration(milliseconds: 100));
        };
      }
      final repo = _RepoPalsu();
      final bimbel = FakeRepoBimbel()
        ..isiProgramTerbit(const [])
        ..isiKeanggotaan(_uid, null);
      addTearDown(bimbel.tutup);
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableAmbilFoto, const {'ada': false}, aksi: Kontrak.aksiAmbilFotoAkun);
      aturLayar(tester, 390, 844);
      await tester.pumpWidget(
        ProviderScope(
          retry: (jumlah, galat) => null,
          overrides: [
            ...overrideBimbel(repo: bimbel, fungsi: fungsi, akun: false, sekarang: waktuAktif),
            layananAuthProvider.overrideWithValue(LayananAuth(auth, penyimpanDraf: PenyimpanDrafMemori())),
            repoProvider.overrideWithValue(repo),
          ],
          child: const PortalApp(),
        ),
      );
      await tester.pump();
      await tester.pump();
      await _profil(tester, (auth: auth, layanan: LayananAuth(auth), repo: repo), penggunaContoh(uid: _uid));
      await tester.pumpAndSettle();
      expect(find.text('Belum ada pendaftaran yang dibuka.'), findsOneWidget);

      repo.profil.add(null);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(auth.currentUser, isNull);
      expect(find.byType(HalamanMasuk), findsOneWidget);
      expect(find.text(_pesan), findsOneWidget);
      final alamat = ProviderScope.containerOf(tester.element(find.byType(HalamanMasuk))).read(ruteProvider).routerDelegate.currentConfiguration.uri;
      expect(alamat.toString(), '/masuk', reason: 'akun berikutnya di tab ini mulai dari berandanya, bukan dari halaman akun yang dihapus');
      await tester.pumpAndSettle(const Duration(seconds: 1));
    });
  }
}
