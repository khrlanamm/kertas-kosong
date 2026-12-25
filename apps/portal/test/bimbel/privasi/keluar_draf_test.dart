import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/layanan/auth.dart';
import 'package:portal/layanan/batas_tulis.dart' show tulisanTertunda;
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/layanan/fungsi.dart';
import 'package:portal/util/bimbel/draf_form.dart';

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import 'bantu_privasi.dart';

// Draf formulir pendaftaran (data pribadi di localStorage) harus hilang saat keluar, hapus akun, dan keluar program. Draf profil
// (sessionStorage) bukan milik satu program, jadi tetap ada saat keluar program.
// Hapus akun juga menghadapi batas waktu: server diberi 300 detik, jadi klien yang kehabisan waktu atau kehilangan login
// SESUDAH panggilan terkirim membaca penghapusan sebagai kemungkinan berhasil.

String _kunci(String uid, String pid, [String peran = 'peserta']) => kunciDrafForm(uid: uid, programId: pid, peran: peran);

/// Draf milik akun ini di dua peran, di program lain, dan di Profil, serta draf akun lain.
PenyimpanDrafMemori _drafBanyak() => PenyimpanDrafMemori({
  'draf-profil/$uidSaya': '{}',
  _kunci(uidSaya, idProgramContoh): '{"v":1}',
  _kunci(uidSaya, idProgramContoh, 'tentor'): '{"v":1}',
  _kunci(uidSaya, 'prog-lain'): '{"v":1}',
  _kunci('uid-lain', idProgramContoh): '{"v":1}',
});

Finder _tombol(String teks) => find.ancestor(of: find.text(teks), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));

Future<void> _tekan(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f.first);
  await tester.pump();
  await tester.tap(f.first);
  await tester.pumpAndSettle();
}

Future<void> _konfirmasi(WidgetTester tester, String kata) async {
  await tester.enterText(find.byType(TextField), kata);
  await tester.pump();
  await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.byType(FilledButton)));
  await tester.pumpAndSettle();
}

/// Layanan auth palsu yang mencatat isi draf saat `keluar` dipanggil.
class _AuthCatat extends AuthLayananPalsu {
  _AuthCatat(this.draf);

  final PenyimpanDrafMemori draf;
  int? drafSaatKeluar;

  @override
  Future<void> keluar() async {
    drafSaatKeluar = draf.isi.length;
    await super.keluar();
  }
}

/// Pengganti `layananAuthProvider` yang menjalankan `LayananAuth` ASLI (di atas `FirebaseAuth` palsu), jadi tombol Keluar di
/// menu akun menempuh jalur yang sama dengan aplikasi sungguhan.
class _AuthAsli extends AuthLayananPalsu {
  _AuthAsli(this._asli);

  final LayananAuth _asli;

  @override
  Future<void> keluar() => _asli.keluar();
}

/// `FirebaseAuth` palsu: `signOut` dan aliran perubahan status masuk yang bisa digerakkan tes.
class _FirebaseAuthPalsu implements FirebaseAuth {
  int keluarDipanggil = 0;
  Object? galat;
  final StreamController<User?> perubahan = StreamController<User?>.broadcast();

  @override
  Stream<User?> authStateChanges() => perubahan.stream;

  @override
  Future<void> signOut() async {
    keluarDipanggil++;
    if (galat != null) throw galat!;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// `FirebaseFunctions` palsu: mencatat nama callable dan batas waktunya.
class _FunctionsPalsu implements FirebaseFunctions {
  final List<({String nama, Duration batas})> panggilan = [];

  @override
  HttpsCallable httpsCallable(String name, {HttpsCallableOptions? options}) {
    panggilan.add((nama: name, batas: options!.timeout));
    return _CallablePalsu();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CallablePalsu implements HttpsCallable {
  @override
  Future<HttpsCallableResult<T>> call<T>([dynamic parameters]) async => _HasilPalsu<T>();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _HasilPalsu<T> implements HttpsCallableResult<T> {
  @override
  T get data => <Object?, Object?>{} as T;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('keluar akun', () {
    testWidgets('tombol Keluar di menu akun menghapus semua draf dan keluar lewat LayananAuth asli', (tester) async {
      final draf = _drafBanyak()..isi['tema'] = 'gelap';
      final firebase = _FirebaseAuthPalsu();
      addTearDown(firebase.perubahan.close);
      await pasangDataSaya(tester, isi: isiLengkap, auth: _AuthAsli(LayananAuth(firebase, penyimpanDraf: draf)));

      await tester.tap(find.byTooltip('Akun'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keluar'));
      await tester.pumpAndSettle();

      expect(firebase.keluarDipanggil, 1);
      expect(draf.isi.keys, ['tema']);
    });

    test('LayananAuth.keluar menghapus semua draf semua akun lalu keluar', () async {
      final draf = _drafBanyak()..isi['tema'] = 'gelap';
      final auth = _FirebaseAuthPalsu();
      await LayananAuth(auth, penyimpanDraf: draf).keluar();
      expect(auth.keluarDipanggil, 1);
      expect(draf.isi.keys, ['tema']);
    });

    test('sesi yang berakhir tanpa tombol Keluar (akun hilang dari aliran status masuk) juga menghapus semua draf', () async {
      final draf = _drafBanyak()..isi['tema'] = 'gelap';
      final auth = _FirebaseAuthPalsu();
      addTearDown(auth.perubahan.close);
      final diterima = <String?>[];
      final langganan = LayananAuth(auth, penyimpanDraf: draf).perubahan.listen((u) => diterima.add(u?.uid));
      addTearDown(langganan.cancel);

      // Selama ada akun yang masuk, draf aman.
      auth.perubahan.add(UserPalsu(uidSaya));
      await pumpEventQueue();
      expect(draf.isi, hasLength(6));

      // Akun hilang (token dicabut, akun dihapus di perangkat lain, keluar di tab lain).
      tulisanTertunda.value = 1;
      addTearDown(() => tulisanTertunda.value = 0);
      auth.perubahan.add(null);
      await pumpEventQueue();
      expect(draf.isi.keys, ['tema']);
      expect(tulisanTertunda.value, 0, reason: 'akun berikutnya tidak ditanya soal simpanan akun ini');
      expect(diterima, [uidSaya, null], reason: 'aliran asli tetap diteruskan apa adanya');
      expect(auth.keluarDipanggil, 0);
    });

    test('tanda baruKeluar hidup sejak keluar berhasil sampai akun berikutnya masuk, dan tidak ada bila keluar gagal', () async {
      final auth = _FirebaseAuthPalsu();
      addTearDown(auth.perubahan.close);
      final layanan = LayananAuth(auth, penyimpanDraf: PenyimpanDrafMemori({}));
      final langganan = layanan.perubahan.listen((_) {});
      addTearDown(langganan.cancel);
      expect(layanan.baruKeluar, isFalse);

      await layanan.keluar();
      auth.perubahan.add(null);
      await pumpEventQueue();
      expect(layanan.baruKeluar, isTrue, reason: 'router membaca tanda ini berkali-kali selama pengalihan');

      auth.perubahan.add(UserPalsu(uidSaya));
      await pumpEventQueue();
      expect(layanan.baruKeluar, isFalse);

      final gagal = LayananAuth(_FirebaseAuthPalsu()..galat = StateError('jaringan'), penyimpanDraf: PenyimpanDrafMemori({}));
      await expectLater(gagal.keluar(), throwsStateError);
      expect(gagal.baruKeluar, isFalse);
    });

    test('tanda daftarLagi hidup sesudah keluarUntukDaftarLagi sampai akun berikutnya masuk, dan tidak ada bila keluar gagal', () async {
      final auth = _FirebaseAuthPalsu();
      addTearDown(auth.perubahan.close);
      final layanan = LayananAuth(auth, penyimpanDraf: PenyimpanDrafMemori({}));
      final langganan = layanan.perubahan.listen((_) {});
      addTearDown(langganan.cancel);
      await layanan.keluar();
      expect(layanan.daftarLagi, isFalse);

      for (final tetapKeTujuan in [false, true]) {
        await layanan.keluarUntukDaftarLagi(tetapKeTujuan: tetapKeTujuan);
        auth.perubahan.add(null);
        await pumpEventQueue();
        expect(layanan.daftarLagi, isTrue);
        expect(layanan.baruKeluar, !tetapKeTujuan, reason: 'tautan pendaftarannya tetap dibawa hanya bila diminta');

        auth.perubahan.add(UserPalsu(uidSaya));
        await pumpEventQueue();
        expect(layanan.daftarLagi, isFalse);
      }

      final gagal = LayananAuth(_FirebaseAuthPalsu()..galat = StateError('jaringan'), penyimpanDraf: PenyimpanDrafMemori({}));
      await expectLater(gagal.keluarUntukDaftarLagi(tetapKeTujuan: false), throwsStateError);
      expect(gagal.daftarLagi, isFalse);
    });

    test('draf tetap terhapus walau keluar dari Firebase gagal', () async {
      final draf = _drafBanyak();
      final auth = _FirebaseAuthPalsu()..galat = StateError('jaringan');
      await expectLater(LayananAuth(auth, penyimpanDraf: draf).keluar(), throwsStateError);
      expect(draf.isi, isEmpty);
    });
  });

  group('hapus akun', () {
    testWidgets('semua draf dihapus sebelum keluar, termasuk draf program lain dan akun lain', (tester) async {
      final draf = _drafBanyak();
      final auth = _AuthCatat(draf);
      final h = await pasangDataSaya(tester, isi: isiLengkap, auth: auth, tambahan: [penyimpanDrafProvider.overrideWithValue(draf)]);
      await _tekan(tester, _tombol('Hapus akun saya'));
      await _konfirmasi(tester, 'HAPUS');

      expect(h.lama.hapusDipanggil, 1);
      expect(auth.keluarDipanggil, 1);
      expect(h.fungsi.kunciPanggilan, isEmpty, reason: 'hapus akun tidak memanggil callable bimbel');
      expect(auth.drafSaatKeluar, 0, reason: 'draf harus sudah hilang saat keluar dipanggil');
      expect(draf.isi, isEmpty);
      expect(h.router.state.uri.path, '/masuk');
    });

    testWidgets('penghapusan yang gagal tidak membuang draf (akunnya masih ada)', (tester) async {
      final draf = _drafBanyak();
      final lama = FungsiLamaPalsu()..galat = const GalatBimbel(kode: 'internal', pesan: 'Terjadi kesalahan di server. Coba lagi.');
      final h = await pasangDataSaya(tester, isi: isiLengkap, lama: lama, tambahan: [penyimpanDrafProvider.overrideWithValue(draf)]);
      await _tekan(tester, _tombol('Hapus akun saya'));
      await _konfirmasi(tester, 'HAPUS');
      expect(h.auth.keluarDipanggil, 0);
      expect(draf.isi, hasLength(5));
    });

    for (final kode in ['deadline-exceeded', 'unauthenticated']) {
      testWidgets('$kode sesudah panggilan dibaca sebagai kemungkinan berhasil: pesan, keluar, ke halaman masuk', (tester) async {
        final draf = _drafBanyak();
        final lama = FungsiLamaPalsu()..galat = FirebaseFunctionsException(code: kode, message: 'x');
        final h = await pasangDataSaya(tester, isi: isiLengkap, lama: lama, tambahan: [penyimpanDrafProvider.overrideWithValue(draf)]);
        await _tekan(tester, _tombol('Hapus akun saya'));
        await _konfirmasi(tester, 'HAPUS');

        expect(lama.hapusDipanggil, 1);
        expect(h.auth.keluarDipanggil, 1);
        expect(h.router.state.uri.path, '/masuk');
        expect(find.textContaining('Penghapusan sedang diproses'), findsOneWidget);
        expect(draf.isi, isEmpty);
      });
    }

    testWidgets('galat jaringan biasa (tidak terjangkau) tetap galat: tidak keluar dan draf aman', (tester) async {
      final draf = _drafBanyak();
      final lama = FungsiLamaPalsu()..galat = FirebaseFunctionsException(code: 'unavailable', message: 'UNAVAILABLE');
      final h = await pasangDataSaya(tester, isi: isiLengkap, lama: lama, tambahan: [penyimpanDrafProvider.overrideWithValue(draf)]);
      await _tekan(tester, _tombol('Hapus akun saya'));
      await _konfirmasi(tester, 'HAPUS');
      expect(h.auth.keluarDipanggil, 0);
      expect(h.router.state.uri.path, '/data-saya');
      expect(find.textContaining('Penghapusan mungkin sudah diproses'), findsOneWidget);
      expect(find.textContaining('Penghapusan sedang diproses'), findsNothing);
      expect(draf.isi, hasLength(5));
    });
  });

  group('keluar dari program', () {
    testWidgets('draf semua peran di program itu dihapus; program lain dan akun lain tetap', (tester) async {
      final draf = _drafBanyak();
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKeluarProgram, {'keluar': true});
      final h = await pasangDataSaya(tester, isi: isiLengkap, fungsi: fungsi, tambahan: [penyimpanDrafProvider.overrideWithValue(draf)]);
      await _tekan(tester, _tombol('Keluar dari program'));
      await _konfirmasi(tester, 'KELUAR');

      expect(fungsi.kunciPanggilan, [Kontrak.callableKeluarProgram]);
      expect(h.lama.hapusDipanggil, 0);
      expect(h.auth.keluarDipanggil, 0);
      expect(draf.isi.keys, unorderedEquals(['draf-profil/$uidSaya', _kunci(uidSaya, 'prog-lain'), _kunci('uid-lain', idProgramContoh)]));
    });

    testWidgets('keluar yang gagal tidak membuang draf', (tester) async {
      final draf = _drafBanyak();
      final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableKeluarProgram, const GalatBimbel(kode: 'aborted', pesan: 'Server sedang sibuk. Coba lagi.'));
      await pasangDataSaya(tester, isi: isiLengkap, fungsi: fungsi, tambahan: [penyimpanDrafProvider.overrideWithValue(draf)]);
      await _tekan(tester, _tombol('Keluar dari program'));
      await _konfirmasi(tester, 'KELUAR');
      expect(draf.isi, hasLength(5));
    });
  });

  group('batas waktu hapus akun', () {
    test('hapusAkunSaya memberi server waktu penuh 300 detik; callable lain tetap 120 detik', () async {
      final f = _FunctionsPalsu();
      final layanan = LayananFungsi(f);
      await layanan.hapusAkunSaya();
      await layanan.batalDaftarProgram('p1');
      expect(f.panggilan.first, (nama: 'hapusAkunSaya', batas: const Duration(seconds: 300)));
      expect(f.panggilan.last, (nama: 'batalDaftarProgram', batas: const Duration(seconds: 120)));
    });
  });
}
